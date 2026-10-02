# Où est Stocké l'État Réel ? Le Rôle du Scheduler

## 1. L'État Réel est Partout ET Nulle Part

### Question : Où est Stocké l'État Réel ?

Réponse courte : **Il n'y a pas un seul endroit.**

L'**état réel** est distribué :
- **etcd** stocke la dernière connaissance de l'état
- **Nœuds** ont l'état réel des Pods (via kubelet)
- **Mémoire des controllers** conservent des caches

### Pour Comprendre, Prenons un Exemple

**Vous créez un Pod** :

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: my-pod
spec:
  containers:
  - name: app
    image: my-app:1.0
```

L'état réel a plusieurs couches :

```
Layer 1 : etcd
  └─ "Il y a un Pod appelé 'my-pod', il devrait tourner"
  └─ Status : phase: Unknown (Kubernetes ne sait pas encore)

Layer 2 : Scheduler
  └─ Lit etcd
  └─ Assigne le Pod au nœud "worker-1"
  └─ Écrit dans etcd : "nodeName: worker-1"

Layer 3 : kubelet sur worker-1
  └─ Lit etcd via une watch
  └─ Voit : "Je dois lancer ce Pod"
  └─ Dit au container runtime : "Lance ce conteneur"
  └─ Rapporte à etcd : "J'ai lancé le conteneur, phase: Running"

Layer 4 : Container Runtime
  └─ Lance vraiment le conteneur
  └─ L'état réel = le processus tourne sur le nœud
```

---

## 2. etcd Stocke Quoi ?

**etcd ne stocke PAS l'état temps-réel exactement.**

**etcd stocke** :
- Le **dernier état connu**
- Les **spécifications** (ce qu'on demande)
- Les **statuts** (dernière mise à jour du kubelet)

### Exemple : etcd et un Pod Crashé

```
T0: Vous créez un Pod
    etcd : status.phase = Unknown

T1: Scheduler assigne au nœud
    etcd : spec.nodeName = worker-1

T2: kubelet lance le conteneur
    etcd : status.phase = Running

T3: Le conteneur crash (vrai crash sur le nœud)
    etcd : status.phase = TOUJOURS Running
    Container Runtime : L'app est morte
    
T4: kubelet détecte le crash (il check la santé)
    kubelet rapporte à etcd : status.phase = Failed
    etcd : status.phase = Failed

T5: ReplicaSet Controller voit que le Pod est Failed
    ReplicaSet Controller crée un nouveau Pod
```

**Donc** : Il peut y avoir un délai entre la réalité (le conteneur est mort) et etcd (qui dit que c'est Running).

Ce délai est normalement **quelques secondes** (heartbeat/watch interval).

---

## 3. Watches: Comment Les Controllers Savent Que Quelque Chose a Changé

### Polling vs Watches

Les controllers **ne pollient pas** etcd toutes les millisecondes.

Ils utilisent des **watches** (WebSockets) :

```
Controller :
  "etcd, dis-moi SI quelque chose change sur les Pods"
  ↓
etcd :
  "OK, je vais te notifier à chaque changement"
  ↓
Controller :
  Écoute passif jusqu'à une notification
```

### Flux avec Watches

```
1. Controller démarre
   └─ etcd : "Je vais regarder les Pods du namespace 'default'"

2. etcd envoie l'état initial
   └─ Liste de tous les Pods

3. Rien ne change pendant 1 heure
   └─ Connexion WebSocket ouverte, pas de trafic

4. Quelqu'un crée un Pod
   └─ etcd notifie tous les watchers : "Nouveau Pod !"

5. Controller reçoit l'event "CREATE my-pod"
   └─ Déclenche la boucle de réconciliation

6. Aucune autre notification jusqu'au prochain changement
```

### Resource Versioning

Chaque objet a un **resourceVersion** :

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: my-pod
  resourceVersion: "12345"  # Incrémenté à chaque changement
spec:
  ...
status:
  phase: Running
```

Quand etcd change un objet, le resourceVersion augmente.

Les watchers reçoivent les objets avec leur nouveau resourceVersion.

---

## 4. Le Scheduler: Pas Juste Un Lecteur d'État

### Qu'est-ce que le Scheduler Vraiment ?

Le **Scheduler** est **un controller spécial** qui gère l'assignement de Pods aux nœuds.

C'est **pas le seul** qui lit l'état. **Tous les controllers le font**.

```
┌─────────────────────────────────────────────────────┐
│         Tous les Controllers Lisent etcd            │
├─────────────────────────────────────────────────────┤
│ • Deployment Controller → lit Deployments           │
│ • ReplicaSet Controller → lit ReplicaSets           │
│ • Scheduler → lit Pods non-assignés                 │
│ • kubelet → lit Pods assignés à ce nœud            │
│ • Service Controller → lit Services                 │
│ • ... (dizaines d'autres)                          │
└─────────────────────────────────────────────────────┘
                    ↓
                  etcd
           (source de vérité)
```

---

## 5. Le Scheduler: Comment ça Fonctionne

### Le Scheduler Observe les Pods Non-Assignés

```
1. Scheduler regarde etcd
   └─ Filtre : "Pods où spec.nodeName == null"

2. Pour chaque Pod sans nœud
   ├─ Lire la spec du Pod (ressources, affinités, tolérances)
   ├─ Lire l'état des nœuds (CPU, mémoire disponibles, labels)
   ├─ Scorer les nœuds (quel est le meilleur match ?)
   ├─ Choisir le meilleur nœud
   └─ Écrire dans etcd : "spec.nodeName = worker-2"

3. kubelet sur worker-2 voit le changement
   └─ "Oh, je dois lancer ce Pod"
```

### Algorithme de Scoring Simplifié

```python
def find_best_node_for_pod(pod):
    candidates = []
    
    for node in all_nodes:
        score = 0
        
        # Check 1: Ressources suffisantes ?
        if node.cpu_available >= pod.cpu_requested:
            score += 10
        else:
            continue  # Pas assez de CPU, passer ce nœud
        
        if node.memory_available >= pod.memory_requested:
            score += 10
        else:
            continue  # Pas assez de RAM, passer ce nœud
        
        # Check 2: Affinités
        if node.labels match pod.nodeSelector:
            score += 5
        
        # Check 3: Tolérances (peut-il supporter les taints du nœud ?)
        if pod.toleration matches node.taints:
            score += 3
        else:
            continue  # Le nœud a des taints que le Pod ne tolère pas
        
        candidates.append((node, score))
    
    best_node = max(candidates, key=lambda x: x[1])
    return best_node
```

---

## 6. Cascade: Comment Tout S'Enchaîne

### Voyage Complet d'une Requête `kubectl apply`

```
T0: kubectl apply -f deployment.yaml
    └─ API Server reçoit, valide, enregistre dans etcd
       etcd: deployment/my-app créé avec replicas: 3

T1: Deployment Controller observe etcd
    └─ Voit deployment "my-app", replicas: 3
    └─ Crée un ReplicaSet avec replicas: 3
       etcd: replicaset/my-app-5d4f7b créé avec replicas: 3

T2: ReplicaSet Controller observe etcd
    └─ Voit replicaset "my-app-5d4f7b", replicas: 3
    └─ Voit 0 Pods actuels
    └─ Crée 3 Pods
       etcd: pod/my-app-5d4f7b-abc, pod/my-app-5d4f7b-def, ...
            (tous avec spec.nodeName = null)

T3: Scheduler observe etcd
    └─ Filtre Pods avec nodeName == null
    └─ Assigne chacun à un nœud
       etcd: pod/my-app-5d4f7b-abc.spec.nodeName = worker-1
            pod/my-app-5d4f7b-def.spec.nodeName = worker-2
            pod/my-app-5d4f7b-ghi.spec.nodeName = worker-1

T4: kubelet sur worker-1 observe etcd
    └─ Voit 2 Pods assignés à worker-1
    └─ Les signale au container runtime
       Container Runtime: Lance mon-app:1.0 (2 conteneurs)
    └─ Rapporte à etcd: phase = Running, ready = true

T5: kubelet sur worker-2 observe etcd
    └─ Voit 1 Pod assigné à worker-2
    └─ Le signale au container runtime
       Container Runtime: Lance mon-app:1.0 (1 conteneur)
    └─ Rapporte à etcd: phase = Running, ready = true

T6: Deployment Controller voit via watch que tous les replicas sont ready
    └─ Rapporte : conditions: [Available=True]

T7: kubectl get deployment my-app
    └─ Affiche: 3/3 ready
```

---

## 7. La Lagence Entre Réalité et etcd

### Scénarios de Décalage

**Scénario 1: Un conteneur crash sur un nœud**

```
T0: Conteneur tourne vraiment sur worker-1
    etcd dit : phase = Running ✓ Synchro

T1: Le conteneur crash (OOM kill, segfault, etc.)
    etcd dit : phase = Running (pas à jour)
    Nœud réel : application est morte

T2: kubelet sur worker-1 détecte (après ~10 secondes)
    └─ Rapporte le crash à etcd
    etcd dit : phase = Failed

T3: ReplicaSet voit la failure
    └─ Crée un nouveau Pod (pour garder 3)

Décalage de temps : ~10 secondes
```

**Scénario 2: Un nœud entier crash**

```
T0: 3 nœuds, tous connectés à etcd
    etcd dit : worker-3.status.conditions = [Ready=True]
    Nœud réel : worker-3 est online ✓ Synchro

T1: worker-3 perd internet (câble coupé)
    etcd dit : worker-3.status.conditions = [Ready=True]
    Nœud réel : worker-3 est offline

T2: kubelet sur worker-3 ne peut plus envoyer de heartbeat
    └─ Node Controller de Kubernetes voit pas de heartbeat

T3: Après ~5 minutes (par défaut)
    └─ Node Controller dit : worker-3.status = NotReady
    etcd dit : worker-3.status.conditions = [Ready=False]

T4: Node Controller commande l'éviction des Pods
    └─ Les Pods sont supprimés de worker-3
    └─ ReplicaSet crée des nouveaux Pods sur d'autres nœuds

Décalage : ~5 minutes avant éviction!
```

### Pourquoi Ce Décalage ?

- **Kubelet rapporte de manière asynchrone** (pas en temps réel)
- **Controllers lisent etcd** (pas la vraie réalité)
- **etcd est une "photo" de l'état** (pas du live streaming)

C'est un **trade-off** :
- ✓ Pas de charge massive en temps réel sur etcd
- ✗ L'état peut être obsolète quelques secondes/minutes

---

## 8. Résumé

### Où est l'État Réel ?

| Couche | Détient | Frais à Jour |
|--------|--------|--------------|
| etcd | Dernière connaissance | Quelques secondes |
| kubelet | État local du nœud | Instantané |
| Controllers | Cache mémoire | Quelques secondes |
| Vrais conteneurs | Vraie exécution | Instantané |

### Le Flux d'Information

```
Vrais Conteneurs
   ↑
   (rapportent)
   ↓
kubelet
   ↑
   (observe, exécute)
   ↓
etcd
   ↑
   (watch + poll)
   ↓
Tous les Controllers (Scheduler, Deployment, ReplicaSet, etc.)
   ↑
   (lisent et décident)
   ↓
etcd (écrivent les modifications)
```

### Le Scheduler

- **Ce n'est pas le seul qui lit l'état**
- **C'est un controller spécialisé** qui assigne les Pods aux nœuds
- **Il observe** les Pods sans nœud
- **Il décide** en lisant les ressources des nœuds
- **Il écrit** la décision dans etcd (spec.nodeName)

### Le Décalage Temporel

- L'état dans etcd peut **lagguer** la vraie réalité
- Delays typiques : secondes à minutes
- C'est intentionnel (scalabilité)
- Les applications doivent être resilient à ce décalage

---

## 8. FAQ: Scheduler et État

### Scheduler Place les Pods, À Quoi Sert kubelet ?

| Composant | Responsabilité |
|-----------|-----------------|
| **Scheduler** | Décider **où** mettre un Pod (quel nœud) |
| **kubelet** | Exécuter le Pod **une fois** qu'il est assigné |

**Flux complet** :
```
1. Scheduler observe : "Pod sans nœud!"
2. Scheduler analyse : "Quel nœud a des ressources?"
3. Scheduler assigne : "nodeName = worker-1"
4. kubelet sur worker-1 observe : "J'ai un Pod à lancer!"
5. kubelet lance le conteneur via container runtime
6. Résultat : Pod tourne sur worker-1
```

### Les Controllers Tournent Sur le Master ?

**OUI.** Les controllers tournent sur le **master node (control plane)**.

```
Master Node (kube-1)
├─ kube-apiserver
├─ etcd
├─ kube-scheduler
└─ kube-controller-manager
   ├─ Deployment Controller (à l'intérieur)
   ├─ ReplicaSet Controller (à l'intérieur)
   ├─ Pod Controller
   ├─ Service Controller
   └─ ... (dizaines d'autres)
```

Les controllers tournent comme **Pods statiques** gérés par kubelet sur le master.

### Les Pods Sont Créés Puis Assignés à un Worker ?

**OUI.** C'est exactement le flux.

**Timeline complète** :
```
T0: Vous créez un Deployment via kubectl
    └─ API Server enregistre dans etcd

T1: Deployment Controller observe
    └─ Crée un ReplicaSet

T2: ReplicaSet Controller observe
    └─ Crée 3 Pods (pas encore assignés)
    └─ etcd : Pod1, Pod2, Pod3 avec nodeName = null

T3: Scheduler observe
    └─ Voit les Pods sans nœud
    ├─ Analyse les nœuds
    ├─ Assigne chacun à un nœud
    └─ etcd : Pod1.nodeName = worker-1, Pod2.nodeName = worker-2, etc.

T4: kubelet sur chaque worker observe
    └─ Voit ses Pods assignés
    ├─ Lance les conteneurs
    └─ Rapporte : phase = Running

T5: Tous les Pods tournent
```

**Important** : Les Pods existent dans etcd **avant** d'être lancés (depuis T2).

---

## 9. Résumé

**État du système** :
- Distribué partout (etcd, kubelet, controllers, conteneurs réels)
- etcd = dernière connaissance
- Délai : quelques secondes (normal et intentionnel)

**Scheduler** :
- Observe les Pods non-assignés
- Choisit un nœud basé sur ressources/affinités
- Écrit la décision dans etcd

**Cascade complète** :
Deployment → ReplicaSet → Pods (non-assignés) → Scheduler assigne → kubelet lance
