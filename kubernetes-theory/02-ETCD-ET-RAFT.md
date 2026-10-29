# etcd: La Base de Données du Cluster Kubernetes

## 1. Qu'est-ce que etcd en Détail ?

**etcd** est une **base de données clé-valeur distribuée et hautement disponible**.

### Caractéristiques Principales

| Aspect | Détail |
|--------|--------|
| **Type** | Base de données clé-valeur (comme Redis) |
| **Persistance** | Données écrites sur disque (durables) |
| **Distribution** | Peut tourner sur plusieurs nœuds avec consensus |
| **Consensus** | Utilise l'algorithme **Raft** |
| **Ordre** | Garantit l'ordre des opérations (FIFO) |
| **Transactions** | Transactions ACID simples |
| **Accès** | REST API (utilise gRPC en interne) |

### Qu'est-ce qui est Stocké dans etcd ?

**TOUT l'état du cluster Kubernetes** :
- Objets Kubernetes : Pods, Services, Deployments, Secrets, ConfigMaps, etc.
- État des nœuds (si un nœud est ready, quel est son CPU/mémoire disponible)
- RBAC : Roles, RoleBindings, ClusterRoles, ClusterRoleBindings
- Événements du cluster
- Leases (pour élection de leader)

### Exemple de Clés dans etcd

```
/kubernetes.io/pods/default/my-pod
  → contient le JSON complet de votre Pod

/kubernetes.io/services/default/my-service
  → contient la définition du Service

/kubernetes.io/secrets/default/my-secret
  → contient le Secret encodé en base64

/kubernetes.io/nodes/worker-1
  → contient l'état du nœud worker-1

/registry/rbac.authorization.k8s.io/roles/default/...
  → contient les rôles RBAC
```

---

## 2. Comment etcd et Kubernetes Interagissent

### L'API Server est le SEUL Point d'Accès à etcd

```
kubelet         ┐
Scheduler       ├─→ API Server ←→ etcd
Controllers     │
You (kubectl)   ┘
```

**Personne ne parle directement à etcd.** Tout passe par l'API Server.

### Pourquoi ?

1. **Sécurité** : L'API Server applique RBAC et les policies
2. **Validation** : L'API Server valide les objets
3. **Admission Controllers** : L'API Server peut refuser ou modifier les requêtes
4. **Consistance** : L'API Server garantit que etcd reçoit des données valides

### Flux d'une Requête `kubectl apply`

```
1. kubectl envoie le YAML à API Server via HTTPS
   └─ Authentification et validation TLS

2. API Server :
   ├─ Vérifie RBAC (êtes-vous autorisé ?)
   ├─ Valide le YAML (syntaxe, champs requis)
   ├─ Appelle les admission controllers (peuvent refuser)
   └─ Enregistre dans etcd

3. etcd sauvegarde sur disque (3+ copies en HA)

4. API Server retourne "OK" à kubectl

5. Les contrôleurs regardent etcd via des watch streams
```

---

## 3. Raft: L'Algorithme de Consensus

### Pourquoi Raft est Important

Si etcd ne tourne que sur **1 serveur** et qu'il crash, vous perdez **tout votre cluster**.

Donc en production, etcd tourne sur **3, 5, ou 7 nœuds** avec consensus.

**Consensus = accord unanime sur l'état.**

### Comment Fonctionne Raft (Simplifié)

Raft garantit que **tous les nœuds etcd ont exactement les mêmes données**.

#### Concept 1 : Leader et Followers

```
┌──────────────┐
│  etcd-1      │  ← LEADER (reçoit les écritures)
│ (term 5)     │
└──────────────┘
        │ heartbeat (keep-alive)
    ┌───┴────┐
    ▼        ▼
┌─────────┐  ┌─────────┐
│ etcd-2  │  │ etcd-3  │  ← FOLLOWERS (copient les données)
│Follower │  │Follower │
└─────────┘  └─────────┘
```

**Leader** : Accepte les écritures, les propage aux followers
**Followers** : Reçoivent et appliquent les écritures

#### Concept 2 : Terms (Termes)

Chaque fois qu'une élection se fait, le "term" augmente.

```
Term 1: etcd-1 est leader
Term 2: etcd-2 devient leader (après crash de etcd-1)
Term 3: etcd-3 devient leader
```

#### Concept 3 : Quorum

Pour qu'une écriture soit validée, **elle doit être sur la majorité des nœuds**.

Exemple avec 3 nœuds (quorum = 2) :

```
1. Vous écrivez sur le leader (etcd-1)
2. Leader envoie aux followers (etcd-2, etcd-3)
3. etcd-1 et etcd-2 ont écrit → Majorité atteinte ✓
4. L'écriture est committée (durée)
5. etcd-1 dit à etcd-3 "applique aussi"
```

### Tolérance aux Pannes

**3 nœuds etcd = peut tolérer 1 panne**
```
Total : 3
Quorum : 2
Pannes tolérées : 1
```

**5 nœuds = peut tolérer 2 pannes**
**7 nœuds = peut tolérer 3 pannes**

---

## 4. Logs Raft (Log Replication)

### Le Log Raft

Chaque nœud etcd maintient un **log** (historique) :

```
Leader etcd-1 :
Index │ Term │ Opération
──────┼──────┼────────────────────────
  1   │  1   │ CREATE Pod "app-1"
  2   │  1   │ CREATE Service "svc-1"
  3   │  2   │ UPDATE Pod "app-1"
  4   │  3   │ DELETE ConfigMap "cfg-1"
  5   │  3   │ CREATE Pod "app-2" ← à appliquer
```

Followers Raft (etcd-2, etcd-3) :
```
Même log jusqu'à l'index 4
Index 5 en attente de la majorité...
```

Une fois que la majorité applique l'index 5 → il devient committed.

### Safety Guarantees (Garanties de Sécurité)

Raft garantit :
1. **Durabilité** : Si une donnée est committée, elle survivra aux pannes
2. **Ordre** : Les écritures sont appliquées dans le même ordre sur tous les nœuds
3. **Pas de split-brain** : Pas deux leaders à la fois (grâce au quorum)

---

## 5. Élection de Leader dans Raft

Quand le leader crash, une élection se déclenche.

### Scénario : etcd-1 (leader) Crash

```
Avant:
etcd-1 (leader) ━━━━━━━━━━ CRASH
etcd-2 (follower) n'entend plus de heartbeat
etcd-3 (follower) n'entend plus de heartbeat

2-3 secondes après le crash:
etcd-2 dit "j'ai pas entendu le leader depuis longtemps"
etcd-2 propose : "Votez pour moi comme nouveau leader"
etcd-3 répond : "OK, je vote pour toi"

Majorité atteinte (2/3) → etcd-2 devient leader
Term augmente : 5 → 6
```

Le changement de leader prend **quelques secondes** (timeout + élection).

---

## 6. Snapshots (Optimisation)

Garder le log Raft indéfiniment est inefficace.

Raft utilise des **snapshots** :

```
Log complet :
Index 1 à 10000 → Prend beaucoup de place

Snapshot :
"À l'index 9000, voici l'état complet de etcd"
Puis garder seulement Index 9001 à 10000
```

etcd prend des snapshots toutes les heures (ou tous les X changements).

---

## 7. Cas Pratique : Ça Marche Comment en Vrai ?

### Vous Appliquez un Pod

```
1. kubectl apply -f pod.yaml
   ↓
2. API Server reçoit
   ├─ Valide la requête
   └─ Appelle etcd.Put("/kubernetes.io/pods/default/my-pod", {...})
   ↓
3. etcd-leader (term 5) reçoit l'écriture
   └─ Ajoute à son log : Index 1000, term 5, CREATE Pod "my-pod"
   ↓
4. etcd-leader envoie aux followers
   └─ etcd-2, etcd-3 reçoivent et écrivent à leur log
   ↓
5. Quand 2/3 ont l'index 1000 → committed
   └─ etcd applique localement
   ├─ etcd-1 applique
   ├─ etcd-2 applique
   └─ etcd-3 applique
   ↓
6. API Server retourne "OK" à kubectl
   ↓
7. Les contrôleurs voient le changement via watch streams
   └─ Deployment controller crée un ReplicaSet
   └─ ReplicaSet controller crée des Pods
```

### etcd-1 Crash au Milieu

```
À l'index 999: tout est synchro sur 3 nœuds
À l'index 1000: etcd-1 doit envoyer, MAIS CRASH!

etcd-2 a reçu l'index 1000 et l'a écrit
etcd-3 n'a rien reçu
etcd-1 crash avant d'envoyer quoi que ce soit

Résultat:
- etcd-2 et etcd-3 reprennent
- Majorité (2/3) élisent etcd-2 comme leader
- etcd-3 regarde etcd-2 : "Attends, toi tu as l'index 1000, donne-moi"
- etcd-3 applique l'index 1000
- etcd-1 revient online
  - Voit que term 6 a élu un nouveau leader
  - Accepte de devenir follower
  - Synchronise le log : "Ah, vous avez l'index 1000, je dois l'appliquer"
  - Applique localement

Résultat final: Tous les 3 nœuds sont synchro!
```

---

## 8. Performance etcd

### Latence

- **Écriture** : 5-10ms (avec 3 nœuds HA)
- **Lecture** : <1ms

### Taille de etcd

- Petit cluster : 50MB à 500MB
- Gros cluster (5000+ Pods) : 1-5GB

C'est **petit et rapide**.

### Limite Pratique

Par défaut, etcd stocke une limite de 2GB. Au-delà, il faut faire du **defragmentation** (qui recompacte la BD).

---

## 8. ACID dans Kubernetes

**ACID** = Garanties de **transactions** dans une base de données.

| Lettre | Signification | Exemple |
|--------|---------------|---------|
| **A**tomicité | Tout ou rien | Écrire 2 enregistrements : les 2 écrivent ou aucun |
| **C**ohérence | État valide avant/après | Pas d'état intermédiaire invalide |
| **I**solement | Transactions indépendantes | Deux transactions ne s'interfèrent pas |
| **D**urabilité | Persisté sur disque | Une fois committed, survit aux pannes |

**etcd garantit ACID** :
- ✓ **Atomicité** : Une écriture dans etcd est tout ou rien
- ✓ **Cohérence** : etcd valide les données
- ✓ **Isolement** : Raft isole les opérations
- ✓ **Durabilité** : Les données persistent sur disque (replicaset Raft)

**Exemple ACID dans etcd** :
```
Vous écrivez un Pod et un Service en même temps
Soit :
  ✓ Les 2 sont dans etcd
  ✗ Aucun n'est dans etcd
  
Jamais : ✓ Pod oui, Service non (état intermédiaire invalide)
```

---

## 9. Leases (Mécanisme de Location)

**Lease** = Un mécanisme de "location avec expiration"

### Concept

Une lease est une **courte durée de "permission" d'utiliser quelque chose**.

```
Lease : "Alice peut utiliser la ressource X pour 15 secondes"
        (après 15 secondes, c'est expiré et quelqu'un d'autre peut l'utiliser)
```

### Utilisation dans Kubernetes

**Leases pour l'élection de leader** :

```
Scénario : Vous avez 3 instances d'un contrôleur

1. Instance 1 crée une Lease : "Je suis le leader (leader-lease)"
   Expiration : 15 secondes

2. Instance 2 et 3 voient la lease
   └─ "OK, quelqu'un est déjà leader, on attend"

3. Après 10 secondes, Instance 1 renouvelle la lease
   └─ Expiration : 15 secondes de plus

4. Après 20 secondes total, Instance 1 crash
   └─ La lease expire (pas renouvelée depuis 15s)

5. Instance 2 dit "La lease est expirée!"
   └─ Crée une nouvelle lease
   └─ Instance 2 devient leader

6. Instance 1 revient
   └─ Voit que Instance 2 a la lease
   └─ Accepte le rôle de follower
```

### Objets Lease dans Kubernetes

```yaml
apiVersion: coordination.k8s.io/v1
kind: Lease
metadata:
  name: my-controller-leader
  namespace: kube-system
spec:
  holderIdentity: instance-1     # Qui a la lease
  leaseDurationSeconds: 15       # Durée avant expiration
  renewTime: 2024-10-02T15:30:00Z  # Dernière fois renouvelée
```

### Où Vous Verrez des Leases

- **controller-manager** : Élection de leader
- **kubelet** : Rapporter sa santé (heartbeat)
- **Vos propres contrôleurs** : Si vous les écrivez

---

## 10. ⚠️ CRITIQUE : État Déclaré vs État Réel

### Confusion Commune

**etcd ne stocke PAS l'état réel du cluster.** 

```
État DÉCLARÉ (dans etcd) :
  "Je veux 3 replicas de nginx"
  
État RÉEL (dans les kubelets) :
  "Il y a 2 replicas nginx et 1 qui démarre"
```

**etcd = source de vérité de vos intentions**  
**Kubelets + conteneurs = la réalité**

Les contrôleurs (ReplicaSet controller, Deployment controller) lisent etcd (état désiré), regardent la réalité (kubelet), et corrigent les écarts.

### Conséquences

- Si vous supprimez un objet d'etcd, l'état réel ne change pas immédiatement
- Si un pod crash, etcd ne le sait pas (seul le kubelet le voit)
- C'est pour cela qu'il y a une boucle de réconciliation

---

## 11. ⚠️ CRITIQUE : Nombre Impair Obligatoire (Split-Brain)

### Pourquoi Pas 2, 4, 6 Nœuds ?

**Scénario : 2 nœuds etcd** 

```
Avant partition :
etcd-1 [OK] ─── etcd-2 [OK]
Quorum = 2 (majorité de 2)

Partition réseau :
etcd-1 [OK] │ │ etcd-2 [OK]

Problème :
- etcd-1 voit : "Que moi, pas de quorum" → bloque les écritures
- etcd-2 voit : "Que moi, pas de quorum" → bloque les écritures
- Mais lequel est le vrai leader ?

SI vous aviez un 3ème client etcd...
- Peut se connecter à etcd-1 et voir une réalité
- Peut se connecter à etcd-2 et voir une **autre** réalité
- SPLIT-BRAIN = Deux versions de la vérité
```

### Scénario : 4 nœuds (Mauvais Mais Pas Catastrophique)

```
etcd-1 etcd-2 etcd-3 etcd-4
Quorum = 3 (majorité de 4)

Partition réseau :
┌─────────────────┐ │ ┌──────┐
│ 1   2   3       │ │ │ 4    │
└─────────────────┘ │ └──────┘

Côté 1 : 3 nœuds → HAS QUORUM (peut écrire!)
Côté 2 : 1 nœud  → PAS quorum (bloque)

Résultat : Les deux côtés ne sont pas d'accord.
Si vous écrivez sur le côté 1, le côté 2 ne verra pas les mises à jour.
Quand la partition se remet, il y a des conflits de fusion.
```

### Scénario : 3 Nœuds (BON)

```
etcd-1 etcd-2 etcd-3
Quorum = 2 (majorité de 3)

Partition réseau :
┌─────────────┐ │ ┌──────┐
│ 1   2       │ │ │ 3    │
└─────────────┘ │ └──────┘

Côté 1 : 2 nœuds → HAS QUORUM ✓ (continue)
Côté 2 : 1 nœud  → PAS quorum ✓ (bloque)

Résultat : Une seule source de vérité (côté 1).
Quand la partition se remet, etcd-3 regarde etcd-1/2, copie les données manquantes.
Pas de conflit !
```

### La Règle

```
Nombre de nœuds   Quorum   Tolère pertes
1                 1        0
3                 2        1 (c'est le minimum de prod)
5                 3        2
7                 4        3
```

**TOUJOURS impair pour éviter le split-brain.**

---

## 12. ⚠️ CRITIQUE : Sauvegarder et Restaurer etcd

### Backup avec `etcdctl`

etcd est sur le **control plane** (sur votre machine de déploiement). 

```bash
# Faire un snapshot (backup) d'etcd
sudo etcdctl snapshot save /backup/etcd-snapshot.db \
  --endpoints=127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key

# Vérifier que le snapshot est bon
sudo etcdctl snapshot status /backup/etcd-snapshot.db
```

### ⚠️ NE PASSEZ PAS par l'API Server

```bash
# ❌ FAUX : Passer par l'API
kubectl get all --all-namespaces > backup.yaml

# Pourquoi : Vous sauvegardez seulement ce que l'API retourne.
# RBAC peut cacher certains secrets.
# Vous perdez les leases, les événements, l'historique etcd.
```

### Restaurer d'un Snapshot

```bash
# Arrêter le cluster Kubernetes
sudo systemctl stop kubelet
sudo systemctl stop etcd  # (ou docker stop etcd si c'est un container)

# Restaurer depuis le snapshot
sudo etcdctl snapshot restore /backup/etcd-snapshot.db \
  --data-dir=/var/lib/etcd-restore

# Remplacer l'ancienne BD
sudo mv /var/lib/etcd /var/lib/etcd-old
sudo mv /var/lib/etcd-restore /var/lib/etcd

# Redémarrer
sudo systemctl start etcd
sudo systemctl start kubelet

# Vérifier
kubectl get nodes  # Doit montrer vos nœuds
```

### Fréquence de Backup

- **Petit cluster (< 100 pods)** : Une fois par jour
- **Cluster production** : Toutes les heures ou tous les 100MB d'etcd

---

## 13. ⚠️ CRITIQUE : Perte du Quorum = Cluster DOWN

### Qu'est-ce qui se passe si etcd perd le quorum ?

**Scénario : 5 nœuds etcd, 3 tombent**

```
Cluster 5 nœuds :
etcd-1 [OK]    étcd-2 [CRASH]
etcd-3 [CRASH] etcd-4 [CRASH]
etcd-5 [OK]

Quorum = 3 (majorité)
Nœuds vivants = 2
2 < 3 → PAS DE QUORUM
```

### Conséquences Catastrophiques

```
L'API server ne peut PLUS :
  ❌ Lire de etcd → kubectl get pods échoue
  ❌ Écrire à etcd → kubectl apply échoue
  ❌ Notifier les changements aux contrôleurs
  
Impact :
  ❌ Impossible créer/modifier/supprimer objets
  ❌ Impossible scaler les replicas
  ❌ Impossible faire rolling updates
  
  ✓ Les pods existants continuent de tourner (pas affectés)
  ✓ Mais c'est un "gel du temps" — rien ne peut changer
```

### Comment Éviter

1. **Nombre impair de membres etcd** (3 minimum)
2. **Topologie external etcd** (ci-dessous)
3. **Monitoring** : Alerter si un nœud etcd tombe
4. **Redondance** : Si 1 nœud etcd tombe, le remplacer rapidement

---

## 14. ⚠️ CRITIQUE : Topologies d'etcd

### Topologie 1 : Stacked etcd (kubeadm par défaut)

```
┌──────────────────────────────┐
│     Control Plane 1          │
│  ┌────────────────────────┐  │
│  │ API server             │  │
│  │ Scheduler              │  │
│  │ Controller Manager     │  │
│  │ kubelet                │  │
│  │ etcd [STATIC POD]      │  │ ← etcd tourne comme Pod
│  └────────────────────────┘  │
└──────────────────────────────┘
```

**Avantages**:
- ✓ Simple à déployer (kubeadm init crée tout)
- ✓ Peu de machines
- ✓ Facile pour un lab

**Risques**:
- ❌ Si le control plane crash, etcd crash aussi
- ❌ Compliqué d'avoir 3 control planes avec 3 etcd stacked (synchronisation délicate)

**Utilisé quand** : Lab, dev, cluster 1-nœud

---

### Topologie 2 : External etcd (Production HA)

```
┌─────────────────────┐  ┌─────────────────────┐  ┌─────────────────────┐
│  Control Plane 1    │  │  Control Plane 2    │  │  Control Plane 3    │
│ ┌───────────────┐   │  │ ┌───────────────┐   │  │ ┌───────────────┐   │
│ │ API server    │   │  │ │ API server    │   │  │ │ API server    │   │
│ │ Scheduler     │   │  │ │ Scheduler     │   │  │ │ Scheduler     │   │
│ │ Controller Mgr│───┼──┼─│ Controller Mgr│───┼──┼─│ Controller Mgr│   │
│ │ kubelet       │   │  │ │ kubelet       │   │  │ │ kubelet       │   │
│ └───────────────┘   │  │ └───────────────┘   │  │ └───────────────┘   │
└─────────────────────┘  └─────────────────────┘  └─────────────────────┘
         │                          │                        │
         └──────────────────────────┼────────────────────────┘
                                    │
         ┌──────────────────────────┼────────────────────────┐
         │                          │                        │
    ┌────▼──────┐            ┌──────▼─────┐            ┌────▼──────┐
    │  etcd-0   │────────────│  etcd-1    │────────────│  etcd-2   │
    │ (données) │ (données)  │ (données)  │ (données)  │ (données) │
    └───────────┘            └────────────┘            └───────────┘

    ← Quorum = 2 (majorité de 3)
    ← Peut perdre 1 nœud etcd
```

**Avantages**:
- ✓ etcd indépendant des control planes
- ✓ Panne d'un control plane ≠ perte d'etcd
- ✓ HA robuste
- ✓ Déploiement complètement automatisable (Ansible, kubeadm join)

**Risques**:
- ❌ Plus de machines (3 pour etcd + 3 pour control planes = 6 machines minimum)
- ❌ Plus complexe à déployer
- ❌ Nécessite de configurer les connexions etcd dans les API servers

**Utilisé quand** : Production, clusters critiques

---

## 15. Résumé

**etcd = Base de données distribuée avec consensus Raft**
- Stocke **tout l'état DÉCLARÉ du cluster Kubernetes** (pas l'état réel)
- API Server est le **seul accès à etcd**
- Raft garantit que tous les nœuds ont les mêmes données
- Leader accepte les écritures, followers les répliquent
- Quorum (majorité) doit valider chaque écriture
- **TOUJOURS nombre IMPAIR** pour éviter split-brain
- Perte du leader = élection automatique en quelques secondes
- Perte du quorum = **cluster DOWN complet**
- Backup avec `etcdctl snapshot save`
- **Production = 3, 5, ou 7 nœuds etcd minimum**
- **Topologies** : Stacked (simple) vs External (HA)
- **ACID guaranties** : Atomicité, Cohérence, Isolement, Durabilité
- **Leases** : Élection de leader, heartbeats, locks distribuées
