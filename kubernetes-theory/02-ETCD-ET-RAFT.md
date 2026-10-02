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

## 10. Résumé

**etcd = Base de données distribuée avec consensus Raft**
- Stocke **tout l'état du cluster Kubernetes**
- API Server est le **seul accès à etcd**
- Raft garantit que tous les nœuds ont les mêmes données
- Leader accepte les écritures, followers les répliquent
- Quorum (majorité) doit valider chaque écriture
- Perte du leader = élection automatique en quelques secondes
- **Production = 3, 5, ou 7 nœuds etcd minimum**
- **ACID guaranties** : Atomicité, Cohérence, Isolement, Durabilité
- **Leases** : Élection de leader, heartbeats, locks distribuées
