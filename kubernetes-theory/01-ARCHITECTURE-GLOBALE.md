# Kubernetes: Architecture Globale

## 1. Worker Nodes = Data-Plane ?

**Oui et non.** C'est nuancé.

### Terminologie Réseautique (Modèle OSI)
Dans les architectures réseau en couches, on parle de:
- **Control Plane** : La logique de décision, les protocoles, les règles
- **Data-Plane** : Les données qui transitent réellement selon ces règles

### Transposé à Kubernetes

**Control Plane (Master Node)**
- API Server, etcd, Scheduler, Controllers
- C'est la **logique de décision** : "Où mettre ce Pod ?", "Cet utilisateur a-t-il le droit ?", "Quel est l'état désiré ?"

**Worker Nodes (Data-Plane)**
- Kubelet, container runtime, kube-proxy
- C'est où **les données (conteneurs) existent réellement**
- Les nœuds exécutent les décisions prises par le control plane

Donc **techniquement oui, les worker nodes sont le data-plane** — c'est là que vos Pods tournent (les "données" utiles).

**Mais en pratique**, Kubernetes mélange les deux concepts : même les nœuds worker ont de la logique (le kubelet qui gère localement).

---

## 2. Master Node vs Worker Node vs Control Plane

### Master Node = Control Plane Node
C'est la **même chose**. "Master" est le vieux terme, "control plane node" est le terme moderne (le terme "master" est remplacé pour éviter les connotations historiques problématiques).

**Composition d'un Control Plane Node :**
```
┌─────────────────────────────────────────┐
│       Control Plane Node (Master)       │
├─────────────────────────────────────────┤
│ • kube-apiserver                        │ → API Server, le cœur nerveux
│ • etcd                                  │ → Base de données de l'état
│ • kube-scheduler                        │ → Décide où mettre les Pods
│ • kube-controller-manager               │ → Lance les contrôleurs
│ • cloud-controller-manager (optionnel)  │ → Intégration cloud (AWS, Azure)
│ • kubelet                               │ → Agent local
│ • kube-proxy                            │ → Réseau
│ • Container runtime (Docker/containerd) │ → Lance les conteneurs
└─────────────────────────────────────────┘
```

**Composition d'un Worker Node :**
```
┌─────────────────────────────────────┐
│        Worker Node                  │
├─────────────────────────────────────┤
│ • kubelet                           │ → Agent local, applique les Pods
│ • kube-proxy                        │ → Réseau et service discovery
│ • Container runtime (Docker)        │ → Lance les conteneurs
│ • (optionnel) CNI plugin            │ → Réseau avancé (Calico, etc.)
│ • (optionnel) Autres agents locaux  │ → Monitoring, logging, etc.
└─────────────────────────────────────┘
```

### Les 5 Composants Essentiels à Chaque Node

**1. kubelet** (obligatoire)
- Agent Kubernetes qui tourne sur chaque nœud
- Lit l'état désiré depuis l'API Server
- Ordonne au container runtime de lancer/arrêter des conteneurs
- Rapporte l'état du nœud et des Pods à l'API Server

**2. kube-proxy** (obligatoire)
- Gère la mise en réseau au niveau nœud
- Crée des règles iptables ou IPVS pour le load-balancing des Services
- Fait en sorte qu'un Service IP soit routé vers les bonnes adresses Pod

**3. Container Runtime** (obligatoire)
- Docker, containerd, CRI-O, etc.
- Lance et arrête les conteneurs
- Gère les images, le stockage, les volumes

**4. CNI Plugin** (dans les worker nodes surtout)
- Container Network Interface plugin
- Configure le réseau des Pods
- Exemples: Calico, Flannel, Weave
- Permet aux Pods de différents nœuds de se parler

**5. Les Control Plane Composants** (sur master seulement)
- API Server
- etcd
- Scheduler
- Controller Manager

---

## 3. Les Trois "Niveaux" de Nœuds

### Niveau Infra: VM/Serveur Physique
```
Linux OS (Ubuntu/RHEL/etc.)
    ↓
Kubelet tourne comme systemd service
    ↓
Container runtime configuré
    ↓
kube-proxy configuré
```

### Niveau Control Plane: Composants Maître
Normalement tournent comme des **Pods statiques** (fichiers YAML dans `/etc/kubernetes/manifests/`)
- L'API Server, etcd, Scheduler, Controller Manager tournent **sur le control plane node lui-même**
- Souvent dans des conteneurs, mais gérés par le kubelet localement

### Niveau Worker: Exécution des Workloads
- Lances des Pods utilisateur (votre app, base de données, etc.)
- Peut aussi avoir des Pods système (monitoring, logging, etc.)

---

## 4. Relation Control Plane ↔ Worker Nodes

```
┌─────────────────────────────────────────────────────────────┐
│              Vous (utilisateur)                             │
│            kubectl apply -f app.yaml                        │
└────────────────────┬────────────────────────────────────────┘
                     │ HTTPS + TLS
                     ▼
         ┌───────────────────────────────────┐
         │   Control Plane (Master Node)    │
         │  ┌─────────────────────────────┐ │
         │  │   API Server                │ │ ← Réceptionne votre requête
         │  └──────────────┬──────────────┘ │
         │                 │                 │
         │  ┌──────────────▼──────────────┐ │
         │  │   etcd (base de données)   │ │ ← Stocke l'état désiré
         │  └──────────────────────────────┘ │
         │                                   │
         │  ┌──────────────────────────────┐ │
         │  │   Scheduler                  │ │ ← Décide où placer le Pod
         │  └──────────────────────────────┘ │
         │                                   │
         │  ┌──────────────────────────────┐ │
         │  │   Controllers                │ │ ← Créent les Pods
         │  └──────────────────────────────┘ │
         └───────────────────────────────────┘
                     │
    ┌────────────────┼────────────────┐
    │ etcd watch     │ API polling    │
    ▼                ▼                ▼
┌──────────┐    ┌──────────┐    ┌──────────┐
│ Worker 1 │    │ Worker 2 │    │ Worker 3 │
│ kubelet  │    │ kubelet  │    │ kubelet  │
│ Pods     │    │ Pods     │    │ Pods     │
└──────────┘    └──────────┘    └──────────┘
```

Les worker nodes font de la **lecture seule** de l'API Server (via le kubelet).
Le control plane node est le **maître de vérité**.

---

## 5. Haute Disponibilité du Control Plane

En production, on ne met **pas un seul control plane node**.

**Configuration HA typique :**
```
    API Requests
         │
    ┌────┼────┐
    ▼    ▼    ▼
   CP1  CP2  CP3  ← 3 Control Plane Nodes
    │    │    │
    └────┼────┘
         │
       etcd
    (cluster Raft)
```

- 3+ Control Plane Nodes
- etcd répliqué entre eux (consensus Raft — voir fichier etcd.md)
- L'API Server runne sur chaque nœud
- Load balancer devant l'API Server

---

## FAQ

### Puis-je avoir seulement 1 Master Node ?

**Oui.** Même avec un seul control plane node, vous pouvez avoir plusieurs worker nodes.

**Configuration Minimale** :
```
┌─────────────────┐
│   Master Node   │  (kubelet, API Server, etcd, Scheduler, Controllers)
│  (1 node)       │
└────────┬────────┘
         │
    ┌────┴─────┐
    ▼          ▼
┌──────┐    ┌──────┐
│ W1   │    │ W2   │  (worker nodes - exécutent les Pods)
└──────┘    └──────┘
```

**Pour Votre Projet** (3 VMs AWS) :
- 1 Master (Control Plane) : kube-1
- 2 Workers : kube-2, kube-3

**⚠️ Limitations** :
- Si le master crash → tout le cluster est hors service
- Les worker nodes continuent à exécuter les Pods
- Mais vous ne pouvez pas créer/modifier/supprimer des objets

**En Production** : 3+ master nodes avec HA (etcd repliqué avec Raft)

---

### Quels sont les différents états des Nœuds ?

Les nœuds Kubernetes ont plusieurs **conditions d'état**.

**Les Conditions Principales** :

| Condition | Meaning | Valeur |
|-----------|---------|--------|
| **Ready** | Le nœud est sain et peut recevoir des Pods | True/False |
| **MemoryPressure** | Mémoire insuffisante | True/False |
| **DiskPressure** | Disque insuffisant | True/False |
| **PIDPressure** | Trop de processus | True/False |
| **NetworkUnavailable** | Le réseau est down | True/False |

**Exemple d'État Complet** :
```yaml
status:
  conditions:
  - lastHeartbeatTime: 2024-10-02T15:30:00Z
    lastTransitionTime: 2024-10-02T10:00:00Z
    message: 'kubelet has sufficient memory available'
    reason: KubeletHasSufficientMemory
    status: "False"
    type: MemoryPressure
  - type: Ready
    status: "True"
    reason: KubeletReady
    message: 'kubelet is posting ready status'
```

**Quand un Nœud Devient NotReady** :
```
T0: Ready = True (normal)
T1: Worker crash / perd internet
    └─ Kubelet ne peut plus envoyer de heartbeat
T2: Après ~40 secondes (timeout par défaut)
    └─ Node Controller voit : Ready = False
T3: Après ~5 minutes (eviction timeout)
    └─ Node Controller supprime les Pods
    └─ ReplicaSet crée des nouveaux Pods
```

---

## Résumé
- **Master Node = Control Plane Node** : Décision, état, orchestration
- **Worker Node** : Exécution des Pods
- **Chaque node a : kubelet + kube-proxy + container runtime**
- **Control plane a en plus : API Server + etcd + Scheduler + Controllers**
- **Worker nodes lisent l'API Server, Control Plane la dirige**
- **1 Master + N Workers est possible** (mais limité en HA)
- **États des nœuds** : Ready, MemoryPressure, DiskPressure, etc.
