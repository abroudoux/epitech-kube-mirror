# Kubernetes: Cours Théorique Complet

Bienvenue dans ce cours sur les fondamentaux de Kubernetes. Ces documents couvrent la théorie pure — comment Kubernetes fonctionne sous le capot.

**Ordre de lecture recommandé :**

## 📚 Les Fichiers

### 1. [01-ARCHITECTURE-GLOBALE.md](01-ARCHITECTURE-GLOBALE.md)
**Réponses à vos questions :**
- ✓ Worker nodes = data-plane ?
- ✓ Master node vs Worker node vs Control Plane
- ✓ Composition de chaque node (kubelet, kube-proxy, container runtime, etc.)
- ✓ Les 5 composants essentiels à chaque node

**Sujets couverts :**
- Architecture générale : Control Plane vs Data-Plane
- Hiérarchie des nœuds
- Composition interne de chaque type de nœud
- Relation Control Plane ↔ Worker Nodes
- Haute disponibilité du Control Plane

**À lire en premier.** Introduit la vision globale de Kubernetes.

---

### 2. [02-ETCD-ET-RAFT.md](02-ETCD-ET-RAFT.md)
**Réponses à vos questions :**
- ✓ Qu'est-ce qu'etcd en détail ?
- ✓ Parle-moi de Raft
- ✓ Comment etcd et Kubernetes interagissent
- ✓ Consensus et réplication

**Sujets couverts :**
- Qu'est-ce que etcd exactement (une base de données clé-valeur)
- Qu'est-ce qui est stocké dans etcd
- L'algorithme Raft (leader, followers, terms, quorum)
- Log Replication et Snapshots
- Tolérance aux pannes
- Cas pratiques de panne et récupération

**À lire après l'architecture.** Introduit la "source de vérité" du système.

---

### 3. [03-RBAC-ET-ADMISSION.md](03-RBAC-ET-ADMISSION.md)
**Réponses à vos questions :**
- ✓ Qu'est-ce qu'une autorisation RBAC ?
- ✓ Je peux contrôler les admission controllers ?
- ✓ Comment RBAC fonctionne en pratique
- ✓ ServiceAccounts et RBAC
- ✓ Webhooks d'admission personnalisés

**Sujets couverts :**
- Authentification vs Autorisation
- Les 4 objets RBAC (Role, RoleBinding, ClusterRole, ClusterRoleBinding)
- Verbes RBAC et API Groups
- ServiceAccounts
- Admission Controllers (Validating vs Mutating)
- Webhooks personnalisés

**À lire après l'architecture.** Introduit la sécurité et la validation des requêtes.

---

### 4. [04-OBJETS-K8S-ET-CONTROLLERS.md](04-OBJETS-K8S-ET-CONTROLLERS.md)
**Réponses à vos questions :**
- ✓ Je ne sais pas ce qu'est un ReplicaSet ?
- ✓ J'aurai besoin d'un cours sur les différents controllers ?
- ✓ Est-ce qu'il y a un controller par objet K8s ?
- ✓ Qu'est-ce qu'un objet Kubernetes exactement ?

**Sujets couverts :**
- Structure universelle des objets Kubernetes (apiVersion, kind, metadata, spec, status)
- Hiérarchie des objets (Ownership : Deployment → ReplicaSet → Pod)
- ReplicaSet vs Deployment
- Boucle de réconciliation (le pattern fondamental)
- Idempotence des controllers
- Liste des principaux controllers
- Autres objets importants (Service, ConfigMap, Secret, PV, PVC, etc.)

**À lire pour comprendre les objets Kubernetes.** Le cœur conceptuel.

---

### 5. [05-ETAT-SYSTEME-ET-SCHEDULER.md](05-ETAT-SYSTEME-ET-SCHEDULER.md)
**Réponses à vos questions :**
- ✓ L'état actuel du système est stocké où ?
- ✓ C'est le scheduler du cluster qui le lit ?
- ✓ Cascade complète : Deployment → Pod → nœud

**Sujets couverts :**
- Où est stocké l'état réel (distribué partout)
- etcd ne stocke que la dernière connaissance
- Watches : comment les controllers savent que quelque chose change
- Le Scheduler en détail (c'est un controller spécial)
- Algorithme de scoring du Scheduler
- Voyage complet d'une requête kubectl apply
- Décalage temporel entre réalité et etcd
- Tolérances aux pannes et récupération

**À lire en dernier.** Relie tout ensemble dans une grande cascade.

---

## 🎯 Navigation par Sujet

**Je veux comprendre...**

| Sujet | Fichier | Sections |
|-------|---------|----------|
| L'architecture générale | 01 | 1-3 |
| Les nœuds et leurs composants | 01 | 2-4 |
| Qu'est-ce qu'etcd | 02 | 1, 2 |
| Raft et consensus | 02 | 3-7 |
| RBAC et sécurité | 03 | 1-5 |
| Admission Controllers | 03 | 6-7 |
| Les objets Kubernetes | 04 | 1-2 |
| ReplicaSet et Deployment | 04 | 2-3 |
| Les controllers | 04 | 4-6 |
| Où est l'état réel | 05 | 1-2 |
| Comment le Scheduler fonctionne | 05 | 4-5 |
| Voyage complet kubectl apply | 05 | 6 |
| Décalages temporels | 05 | 7 |

---

## 💡 Concepts Clés à Retenir

### Control Plane vs Data-Plane
- **Control Plane** (Master) : Décision, orchestration, etcd
- **Data-Plane** (Workers) : Exécution des Pods

### spec vs status
- **spec** : L'état **désiré** (ce que vous demandez)
- **status** : L'état **réel** (ce qui existe vraiment)

### Boucle de Réconciliation
- Controllers tournent en boucle infinie
- Ils rapprochent status de spec
- Ils sont idempotents

### etcd = Source de Vérité
- Tout passe par l'API Server
- etcd est le seul point de persistance
- Raft garantit la consistance

### Watches et Événements
- Controllers ne pollient pas
- Ils écoutent les changements via WebSockets
- Notification immédiate quand quelque chose change

### Le Scheduler
- C'est un controller parmi d'autres
- Il assigne les Pods aux nœuds
- Il score les nœuds selon les ressources et contraintes

---

## 📝 Comment Utiliser Ce Cours

1. **Lisez dans l'ordre** : 01 → 02 → 03 → 04 → 05
2. **Notez les concepts clés** : Les tables et diagrammes sont essentiels
3. **Créez des mental maps** : Dessinez comment les composants communiquent
4. **Posez des questions** : Chaque section a des détails qui peuvent sembler denses
5. **Relisez les sections** : La théorie Kubernetes demande plusieurs passages

---

## 🔗 Connections entre Fichiers

```
01: Architecture
  ↓ Les nœuds contiennent...
02: etcd + Raft (Control Plane stocke dans etcd)
  ↓ Accès sécurisé via...
03: RBAC + Admission (contrôlent l'accès à etcd)
  ↓ Objets Kubernetes dans etcd...
04: Objets K8s + Controllers (réconciliation)
  ↓ Controllers observent via...
05: Watches et Scheduler (exécution)
```

---

## ❓ Vos Questions Couvertes

Voici comment vos questions sont distribuées dans le cours :

### Questions d'Architecture
- **Worker nodes = data-plane?** → 01, section 1
- **Master nodes vs Worker nodes vs Control Plane?** → 01, sections 2-3
- **Composition des nœuds?** → 01, sections 2-3
- **kubelet et kube-proxy?** → 01, section 3

### Questions de Stockage & Consensus
- **Qu'est-ce qu'etcd en détail?** → 02, sections 1-2
- **Raft?** → 02, sections 3-7
- **Où l'état est stocké?** → 05, sections 1-3

### Questions de Sécurité & Contrôle
- **RBAC?** → 03, sections 1-5
- **Admission Controllers contrôlables?** → 03, sections 6-7

### Questions d'Orchestration
- **ReplicaSet?** → 04, section 2
- **Controllers?** → 04, sections 4-6
- **Un controller par objet?** → 04, section 3
- **Objet Kubernetes?** → 04, section 1

### Questions d'Exécution
- **État réel stocké où?** → 05, sections 1-2
- **Scheduler lit l'état?** → 05, sections 4-5
- **Cascade complète?** → 05, section 6

---

## 🚀 Prochaines Étapes

Une fois ce cours terminé, vous pourrez :
- ✓ Expliquer ce qui se passe exactement quand vous faites `kubectl apply`
- ✓ Comprendre pourquoi les Pods tournent sur certains nœuds (scheduling)
- ✓ Savoir comment etcd garantit la consistance (Raft)
- ✓ Configurer RBAC pour contrôler les accès
- ✓ Comprendre les admission controllers et les webhooks
- ✓ Déboguer les problèmes de synchronisation (lag etcd/réalité)

Après ça, vous serez prêt pour :
- Apprendre les détails d'outils comme **Traefik** (Ingress), **Keycloak** (OIDC), **ArgoCD** (GitOps)
- Configurer des **NetworkPolicies** (isolation réseau)
- Déployer des **StatefulSets** (application stateful)
- Mettre en place de la **haute disponibilité** et du **disaster recovery**

---

**Bon apprentissage ! 🎓**
