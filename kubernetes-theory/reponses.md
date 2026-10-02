# Réponses aux Questions Kubernetes

## Q1. Qu'est-ce qu'un CNI ?

**CNI = Container Network Interface** (Interface Réseau des Conteneurs)

### Définition

CNI est un **plugin réseau** qui configure le réseau pour les conteneurs/Pods dans Kubernetes.

Son rôle : **Faire communiquer les Pods** sur le même cluster et sur d'autres nœuds.

### Pourquoi c'est Nécessaire ?

Par défaut, chaque Pod a sa propre interface réseau isolée. Sans CNI :
- Pod sur worker-1 ne peut pas parler à Pod sur worker-2
- Pas de service discovery

CNI crée un **réseau virtuel** qui relie tous les nœuds.

### Comment ça Fonctionne

Quand le Scheduler assigne un Pod à un nœud :

```
1. kubelet dit au container runtime : "Lance ce conteneur"
2. Container runtime crée le conteneur (sans réseau)
3. Container runtime appelle le CNI plugin
4. CNI plugin :
   ├─ Crée une interface virtuelle dans le conteneur
   ├─ L'assigne une IP (depuis un pool d'IPs)
   ├─ Configure le routage vers les autres nœuds
   └─ Enregistre l'IP quelque part pour la découverte
5. Pod peut maintenant communiquer avec d'autres Pods
```

### Exemples de CNI Plugins

| Plugin | Caractéristique |
|--------|-----------------|
| **Calico** | Sécurité avancée, NetworkPolicies, performant |
| **Flannel** | Simple, overlay réseau |
| **Weave** | Mesh réseau, facile à déployer |
| **Cilium** | Très performant, eBPF, observabilité |
| **AWS VPC CNI** | Utilise le VPC AWS native |

### Pour Votre Projet

Vous allez installer **un seul CNI plugin** pour tout le cluster. Il s'installe comme des Pods (DaemonSet) sur chaque nœud.

```yaml
# Exemple : installer Calico
kubectl apply -f https://docs.projectcalico.org/manifests/tigera-operator.yaml
```

---

## Q2. Je n'ai qu'un Master Node Donc ?

Non. Même avec **un seul control plane node**, vous pouvez avoir **plusieurs worker nodes**.

### Configuration Minimale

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

### Cas de Votre Projet

D'après vos milestones (3 VMs AWS) :
- **1 Master (Control Plane)** : kube-1
- **2 Workers** : kube-2, kube-3

### Limitations d'un Seul Master

⚠️ **Problèmes** :
- Si le master crash → **tout le cluster est hors service**
- Les worker nodes continuent à exécuter les Pods, mais vous ne pouvez pas :
  - Créer/modifier/supprimer des objets
  - Accéder à l'API Server
  - Appliquer des mises à jour

✓ **En production** : 3+ master nodes avec HA (etcd repliqué avec Raft)

✓ **Pour votre démo** : 1 master suffit (acceptable pour un lab)

---

## Q3. Refais-moi un Point sur systemd

**systemd** est un **gestionnaire de services Linux** qui lance et supervise les processus.

### Relation avec Kubernetes

Kubernetes **tourne en tant que service systemd** sur chaque nœud :

```
Linux OS
  ├─ systemd (PID 1)
  │   ├─ kubelet.service  ← Lance le kubelet
  │   ├─ docker.service   ← Lance Docker/container runtime
  │   └─ kube-proxy.service ← Lance kube-proxy
  │
  └─ Autres services (SSH, networking, etc.)
```

### Cycle de Vie d'un Service systemd

```
1. systemctl start kubelet
   └─ systemd lance le processus kubelet

2. systemd supervise le processus
   └─ Si le processus crash, systemd peut le redémarrer

3. systemctl status kubelet
   └─ Affiche l'état du processus

4. systemctl stop kubelet
   └─ Arrête le processus
```

### Fichier de Configuration systemd

Sur chaque nœud Kubernetes, il y a un fichier `/etc/systemd/system/kubelet.service` :

```ini
[Unit]
Description=kubelet: The Kubernetes Node Agent
After=docker.service

[Service]
Type=notify
ExecStart=/usr/bin/kubelet
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
```

### Pour Votre Projet

Quand vous allez configurer les nœuds avec Ansible :
```yaml
- name: Start kubelet
  systemd:
    name: kubelet
    state: started
    enabled: yes  # Autostart au boot
```

### Utilité de systemd pour Kubernetes

- ✓ Redémarrage automatique si kubelet crash
- ✓ Gestion centralisée des logs (journalctl)
- ✓ Démarrage/arrêt facile
- ✓ Intégration OS native

---

## Q4. Modèle ISO et Différentes Couches

**ISO = International Organization for Standardization**

Le **Modèle OSI (Open Systems Interconnection)** est le modèle réseau standard avec **7 couches**.

### Les 7 Couches (de bas en haut)

```
┌─────────────────────────────────────────────────┐
│ 7. Application        │ HTTP, HTTPS, FTP, DNS   │
├─────────────────────────────────────────────────┤
│ 6. Presentation       │ Compression, chiffrement│
├─────────────────────────────────────────────────┤
│ 5. Session            │ Gestion de connexion    │
├─────────────────────────────────────────────────┤
│ 4. Transport          │ TCP, UDP                │
├─────────────────────────────────────────────────┤
│ 3. Network (Réseau)   │ IP, Routing             │
├─────────────────────────────────────────────────┤
│ 2. Data Link          │ Ethernet, MAC           │
├─────────────────────────────────────────────────┤
│ 1. Physical           │ Câbles, signaux         │
└─────────────────────────────────────────────────┘
```

### Explication Simple

Quand vous envoyez un email (couche 7 : Application) :

```
7. Application
   └─ Votre email client (Gmail)
     ↓ Ajoute l'en-tête email (De, À, Sujet)

6. Presentation
   └─ Chiffre le message

5. Session
   └─ Établit une connexion TCP avec le serveur

4. Transport
   └─ Encapsule dans un paquet TCP (ajoute port source/destination)
     ↓ Paquet TCP

3. Network (Réseau)
   └─ Encapsule dans un paquet IP (ajoute IP source/destination)
     ↓ Paquet IP

2. Data Link
   └─ Encapsule dans une trame Ethernet (ajoute MAC source/destination)
     ↓ Trame Ethernet

1. Physical
   └─ Convertit en signaux électriques/optiques
     ↓ Envoie sur le câble
```

Le serveur reçoit et **démultiplex** (enlève les enveloppes) de bas en haut.

### Transposé à Kubernetes

```
7. Application     ← Votre app (nginx, base de données)
6. Presentation    ← TLS/SSL (chiffrement)
5. Session         ← Connexion TCP persistante
4. Transport       ← Protocoles TCP/UDP
3. Network         ← IP, routage (kube-proxy crée les IPs virtuelles)
2. Data Link       ← Ethernet, MAC
1. Physical        ← Câbles de réseau physiques
```

Les **Services Kubernetes** opèrent à la **couche 3-4** (Network/Transport).

---

## Q5. Scheduler Place les Pods, À Quoi Sert le kubelet Alors ?

### Responsabilités Séparées

| Composant | Responsabilité |
|-----------|-----------------|
| **Scheduler** | Décider **où** mettre un Pod (quel nœud) |
| **kubelet** | Exécuter le Pod **une fois** qu'il est assigné |

### Flux Complet

```
1. Vous créez un Pod
   └─ etcd : Pod créé avec nodeName = null

2. Scheduler observe
   └─ "Y a un Pod sans nœud!"
   ├─ Analyse les ressources
   ├─ Choisit worker-1
   └─ Écrit dans etcd : nodeName = "worker-1"

3. kubelet sur worker-1 observe
   └─ "Oh! Il y a un Pod assigné à mon nœud!"
   ├─ Lance le container runtime
   ├─ Crée le conteneur
   ├─ Assigne une IP (via CNI)
   ├─ Démarre le conteneur
   ├─ Supervise le conteneur (health checks)
   └─ Rapporte l'état à etcd

4. Résultat : Pod tourne sur worker-1
```

### Analogie

- **Scheduler** = Le recruteur qui décide "Tu vas au bureau de Paris"
- **kubelet** = Le manager qui dit "Allez, démarre et bosse!"

---

## Q6. FIFO ? ACID ?

### FIFO = First In, First Out

**FIFO** = "Le premier entré est le premier sorti"

C'est une **structure de données** (queue).

#### Exemple

```
Queue : [A, B, C]

Ajouter D : [A, B, C, D]
Retirer (FIFO) : Retire A → [B, C, D]
```

#### Lien avec Kubernetes

Kubernetes a une **queue de Pods en attente de scheduling** :

```
Pods à scheduler : [Pod1, Pod2, Pod3]

Scheduler traite : Pod1 en premier (arrivé en premier)
```

Mais Kubernetes **n'est pas strictement FIFO** :
- Les Pods avec priorité plus haute peuvent passer avant
- Les Pods avec contraintes peuvent être placés en dernier

### ACID = Atomicité, Cohérence, Isolement, Durabilité

**ACID** = Garanties de **transactions** dans une base de données.

| Lettre | Signification | Exemple |
|--------|---------------|---------|
| **A**tomicité | Tout ou rien | Écrire 2 enregistrements : les 2 écrivent ou aucun |
| **C**ohérence | État valide avant/après | Pas d'état intermédiaire invalide |
| **I**solement | Transactions indépendantes | Deux transactions ne s'interfèrent pas |
| **D**urabilité | Persisté sur disque | Une fois committed, survit aux pannes |

#### Lien avec Kubernetes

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

## Q7. Fonctionnement gRPC ?

**gRPC = Google Remote Procedure Call**

### Définition Simple

gRPC est un **protocole de communication rapide et léger** entre services.

### Comparaison avec REST/HTTP

| Aspect | HTTP/REST | gRPC |
|--------|-----------|------|
| **Protocole** | HTTP 1.1 | HTTP/2 |
| **Format données** | JSON (texte) | Protocol Buffers (binaire) |
| **Vitesse** | Lent (texte) | Rapide (binaire) |
| **Connection** | Request-Response | Stream bidirectionnel |
| **Taille message** | Gros (JSON verbeux) | Petit (binaire compact) |

### Exemple REST vs gRPC

**REST :**
```http
GET /api/pods HTTP/1.1
Host: api.kubernetes.io

200 OK
[
  {"name": "pod1", "phase": "Running"},
  {"name": "pod2", "phase": "Pending"}
]
```

**gRPC :**
```protobuf
service Kubernetes {
  rpc ListPods (Namespace) returns (PodList);
}
```
```
Envoie : Données binaires compressées
Reçoit : Réponse en streaming binaire
```

### Pourquoi Kubernetes Utilise gRPC

- ✓ **Très rapide** : Communication inter-composants
- ✓ **Binaire** : Moins de données sur le réseau
- ✓ **Streaming** : Envoyer/recevoir des flots de données
- ✓ **HTTP/2** : Multiplexing natif

**Exemples dans Kubernetes** :
- `kubelet ↔ container runtime` : via gRPC (CRI - Container Runtime Interface)
- `kube-proxy ↔ Kernel` : peut utiliser gRPC
- Plugins externes : souvent gRPC

### Protocol Buffers (Protobuf)

C'est le format de sérialisation utilisé par gRPC.

```protobuf
message Pod {
  string name = 1;
  string namespace = 2;
  string phase = 3;
}
```

Compilé en binaire très compact.

---

## Q8. Différences Secrets et ConfigMaps ?

### Résumé Rapide

| Aspect | ConfigMap | Secret |
|--------|-----------|--------|
| **But** | Configuration non-sensible | Données sensibles |
| **Taille** | Jusqu'à 1MB | Jusqu'à 1MB |
| **Encodage** | Clair | Base64 (pas chiffré par défaut!) |
| **Exemple** | Variables d'env, config files | Mots de passe, tokens |
| **Indexé** | Non | Oui (pour les recherches) |

### ConfigMap en Détail

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: app-config
data:
  DATABASE_HOST: "postgres.default.svc.cluster.local"
  DEBUG: "true"
  app.properties: |
    server.port=8080
    server.timeout=30s
```

**Utilisation dans un Pod** :
```yaml
spec:
  containers:
  - name: app
    image: my-app:1.0
    env:
    - name: DATABASE_HOST
      valueFrom:
        configMapKeyRef:
          name: app-config
          key: DATABASE_HOST
    volumeMounts:
    - name: config
      mountPath: /etc/config
  volumes:
  - name: config
    configMap:
      name: app-config
```

### Secret en Détail

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: db-creds
type: Opaque
data:
  username: YWRtaW4=        # base64 de "admin"
  password: cGFzc3dvcmQx=  # base64 de "password1"
```

**Important** : Base64 **n'est pas du chiffrement** ! C'est juste de l'encodage.

```bash
echo "YWRtaW4=" | base64 -d
# Résultat : admin
```

N'importe qui avec accès à etcd peut décoder les Secrets!

**Solution** : Chiffrer les Secrets dans etcd
```yaml
# API Server config
--encryption-provider-config=/etc/kubernetes/enc-config.yaml
```

### Types de Secrets

```yaml
type: Opaque                    # Par défaut
type: kubernetes.io/dockercfg   # Authentification Docker Registry
type: kubernetes.io/service-account-token  # Token ServiceAccount
type: tls                       # Certificats TLS
type: basic-auth                # HTTP Basic Auth
```

### Cas d'Usage

**ConfigMap** :
- Fichiers de configuration
- Variables d'environnement publiques
- URLs de services

**Secret** :
- Mots de passe
- Tokens API
- Clés privées TLS
- Credentials Docker

---

## Q9. Différences Services et Deployments ?

### Résumé Rapide

| Aspect | Deployment | Service |
|--------|-----------|---------|
| **Rôle** | Orchestrer les Pods (combien, quelle image) | Exposer les Pods (découverte + load-balancing) |
| **Crée** | Pods (via ReplicaSet) | Pas de Pods, juste du routage |
| **IP** | Chaque Pod a une IP éphémère | Une IP virtuelle stable |
| **Persistance** | L'IP Pod change à chaque redémarrage | L'IP Service ne change jamais |

### Analogie

- **Deployment** = "J'aimerais 3 copies de mon app"
- **Service** = "Accédez à ces copies via UNE adresse IP"

### Flux Complet

```
1. Créer Deployment
   └─ Crée ReplicaSet
     └─ Crée 3 Pods
        ├─ Pod1 : IP 10.0.1.5 (éphémère)
        ├─ Pod2 : IP 10.0.1.6 (éphémère)
        └─ Pod3 : IP 10.0.1.7 (éphémère)

2. Créer Service
   └─ Assigne une IP virtuelle : 10.1.0.5 (stable)
   └─ Crée des règles : 
      Si quelqu'un accède à 10.1.0.5:80
      → Route vers Pod1:8080, Pod2:8080, ou Pod3:8080

3. Utiliser le Service
   Client: curl http://10.1.0.5:80
           └─ Service route vers un des Pods (round-robin)
```

### Exemple YAML

```yaml
---
# Deployment
apiVersion: apps/v1
kind: Deployment
metadata:
  name: nginx
spec:
  replicas: 3
  selector:
    matchLabels:
      app: nginx
  template:
    metadata:
      labels:
        app: nginx
    spec:
      containers:
      - name: nginx
        image: nginx:1.0
        ports:
        - containerPort: 8080
---
# Service
apiVersion: v1
kind: Service
metadata:
  name: nginx-svc
spec:
  type: ClusterIP
  selector:
    app: nginx  # Relie le Service aux Pods du Deployment
  ports:
  - port: 80
    targetPort: 8080
```

---

## Q10. Différents États des Nodes ?

Les nœuds Kubernetes ont plusieurs **conditions d'état**.

### Les Conditions Principales

| Condition | Meaning | Valeur |
|-----------|---------|--------|
| **Ready** | Le nœud est sain et peut recevoir des Pods | True/False |
| **MemoryPressure** | Mémoire insuffisante | True/False |
| **DiskPressure** | Disque insuffisant | True/False |
| **PIDPressure** | Trop de processus | True/False |
| **NetworkUnavailable** | Le réseau est down | True/False |

### Exemple d'État Complet

```yaml
status:
  conditions:
  - lastHeartbeatTime: 2024-10-02T15:30:00Z
    lastTransitionTime: 2024-10-02T10:00:00Z
    message: 'kubelet has sufficient memory available'
    reason: KubeletHasSufficientMemory
    status: "False"
    type: MemoryPressure
  - lastHeartbeatTime: 2024-10-02T15:30:00Z
    lastTransitionTime: 2024-10-02T10:00:00Z
    message: 'kubelet has no disk pressure'
    reason: KubeletHasNoDiskPressure
    status: "False"
    type: DiskPressure
  - lastHeartbeatTime: 2024-10-02T15:30:00Z
    lastTransitionTime: 2024-10-02T10:00:00Z
    message: 'kubelet has sufficient PID available'
    reason: KubeletHasSufficientPID
    status: "False"
    type: PIDPressure
  - lastHeartbeatTime: 2024-10-02T15:30:00Z
    lastTransitionTime: 2024-10-02T10:00:00Z
    message: 'kubelet is posting ready status'
    reason: KubeletReady
    status: "True"
    type: Ready
  - lastHeartbeatTime: 2024-10-02T15:30:00Z
    lastTransitionTime: 2024-10-02T10:00:00Z
    message: 'weave is running'
    reason: NetworkReady
    status: "False"
    type: NetworkUnavailable
```

### Interprétation

Ce nœud est **Ready** (status = True) ✓
- Pas de MemoryPressure
- Pas de DiskPressure
- Pas de PIDPressure

### Quand un Nœud Devient NotReady

```
Scénario : worker-1 crash

T0: Ready = True (normal)

T1: Worker-1 perd la connexion réseau
    └─ Kubelet ne peut plus envoyer de heartbeat

T2: Après ~40 secondes (timeout par défaut)
    └─ Node Controller voit : Ready = False

T3: Après ~5 minutes (eviction timeout)
    └─ Node Controller supprime les Pods
    └─ ReplicaSet crée des nouveaux Pods
```

---

## Q11. Roles vs RoleBindings vs ClusterRoles vs ClusterRoleBindings ?

### Matrice Rapide

| Objet | Scope | Rôle |
|-------|-------|------|
| **Role** | **Namespace** | Défini les permissions dans un namespace |
| **RoleBinding** | **Namespace** | Attache un Role à des utilisateurs (dans 1 namespace) |
| **ClusterRole** | **Cluster** | Défini les permissions sur tout le cluster |
| **ClusterRoleBinding** | **Cluster** | Attache un ClusterRole à des utilisateurs (sur tout le cluster) |

### Analogie Poste-Emploi

- **Role** = Une "offre d'emploi" pour un poste (Dev Senior, Security Engineer)
- **RoleBinding** = Vous embauchez Alice au poste (Dev Senior)
- **ClusterRole** = Une offre d'emploi au niveau entreprise (CEO, CTO)
- **ClusterRoleBinding** = Alice est CTO (partout dans l'entreprise)

### Exemple Complet

```yaml
---
# 1. Role : "développeur Python" dans le namespace 'production'
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  namespace: production
  name: python-dev
rules:
- apiGroups: [""]
  resources: ["pods", "services"]
  verbs: ["get", "list", "create", "update"]
- apiGroups: ["apps"]
  resources: ["deployments"]
  verbs: ["get", "list"]

---
# 2. RoleBinding : Embauche Alice comme "python-dev"
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  namespace: production
  name: alice-is-dev
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: python-dev
subjects:
- kind: User
  name: alice
  apiGroup: rbac.authorization.k8s.io

---
# 3. ClusterRole : "admin cluster" partout
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: cluster-admin
rules:
- apiGroups: ["*"]
  resources: ["*"]
  verbs: ["*"]

---
# 4. ClusterRoleBinding : Alice est admin partout
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: alice-cluster-admin
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: cluster-admin
subjects:
- kind: User
  name: alice
```

### Permissions d'Alice

```
namespace: production
  ✓ get/list/create/update Pods et Services
  ✓ get/list Deployments

namespace: default
  ✗ Rien (Role est limité au namespace 'production')

namespace: kube-system
  ✗ Rien (Role est limité au namespace 'production')

Mais aussi ClusterRoleBinding pour cluster-admin
  ✓ PARTOUT : peut tout faire
  
Résultat final : Alice peut tout faire (cluster-admin prime)
```

---

## Q12. Leases ?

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

## Q13. Admission Controllers ? Fonctionnement ?

### Qu'est-ce que c'est ?

**Admission Controllers** = Composants qui **valident, mutent, ou refusent** les requêtes **avant qu'elles soient écrites dans etcd**.

### Position dans le Flux

```
Requête kubectl apply
   ↓
Authentification (êtes-vous ?)
   ↓
RBAC (avez-vous le droit ?)
   ↓
🔴 Admission Controllers ← Vous êtes ici
   ├─ Validating : "Cette requête est-elle valide ?"
   └─ Mutating : "Je vais modifier cette requête"
   ↓
Enregistrement dans etcd ✓
```

### Types d'Admission Controllers

#### 1. Validating (Refusent les Requêtes)

```yaml
# Exemple : PodSecurityPolicy validator
"Seules les images Docker signées sont autorisées"

Si vous créez un Pod avec image: "untrusted:latest"
  → Admission Controller refuse → 403 Forbidden
```

#### 2. Mutating (Modifient les Requêtes)

```yaml
# Exemple : DefaultStorageClass mutator
"Si je crée un PVC sans StorageClass, ajouter la classe par défaut"

Vous créez :
  spec:
    storageClassName: <vide>

Admission Controller mute en :
  spec:
    storageClassName: "default"

Puis enregistre dans etcd
```

### Admission Controllers Intégrés

| Controller | Type | Rôle |
|-----------|------|------|
| `NamespaceLifecycle` | V | Empêche les Pods dans un namespace terminé |
| `LimitRanger` | V | Valide les limites de ressources |
| `ServiceAccount` | M | Ajoute un ServiceAccount par défaut |
| `DefaultStorageClass` | M | Ajoute une StorageClass par défaut |
| `ResourceQuota` | V | Limite la consommation par namespace |

### Webhooks Personnalisés

Vous pouvez créer **vos propres admission controllers** via webhooks :

```yaml
apiVersion: admissionregistration.k8s.io/v1
kind: ValidatingWebhookConfiguration
metadata:
  name: my-validator
webhooks:
- name: validator.example.com
  clientConfig:
    service:
      name: my-validator-service
      namespace: default
      path: "/validate"
    caBundle: <cert>
  rules:
  - operations: ["CREATE"]
    apiGroups: [""]
    apiVersions: ["v1"]
    resources: ["pods"]
  failurePolicy: Fail  # Si le webhook crashe, refuse la requête
  namespaceSelector:
    matchLabels:
      validation: enabled
```

Quand quelqu'un crée un Pod dans un namespace avec label `validation: enabled` :

```
1. API Server voit le Pod
2. Appelle votre webhook HTTP
   POST https://my-validator-service/validate
   Body: {Pod spec}

3. Votre serveur répond :
   - 200 OK : "C'est bon, continue"
   - 400 Rejected : "Refuse ce Pod"

4. Selon la réponse, API Server continue ou rejette
```

### Ordre d'Exécution

Même si plusieurs admission controllers s'appliquent :

```
Requête
  ↓
Mutating Webhook 1
  ↓
Mutating Webhook 2
  ↓
Validating Webhook 1
  ↓
Validating Webhook 2
  ↓
(si tout OK) → etcd
```

Tous les mutating d'abord, puis tous les validating.

---

## Q14. ReplicaSet ?

Déjà répondu en détail dans le fichier **04-OBJETS-K8S-ET-CONTROLLERS.md, section 2**.

### Résumé Rapide

**ReplicaSet** = "Je veux N copies de ce template de Pod qui tournent **toujours**"

```yaml
apiVersion: apps/v1
kind: ReplicaSet
metadata:
  name: nginx-rs
spec:
  replicas: 3
  selector:
    matchLabels:
      app: nginx
  template:
    metadata:
      labels:
        app: nginx
    spec:
      containers:
      - name: nginx
        image: nginx:1.0
```

**Fonctionnement** :
- Si un Pod tombe → ReplicaSet en crée un nouveau
- Si vous en stoppez un → ReplicaSet le relance
- Si vous en augmentez `replicas` de 3 à 5 → Crée 2 nouveaux

**ReplicaSet vs Deployment** :
- **ReplicaSet** : Gère seulement "N copies"
- **Deployment** : ReplicaSet + rolling updates + historique

(Voir 04-OBJETS-K8S-ET-CONTROLLERS.md section 2 pour plus de détails)

---

## Q15. apiVersion ? Pourquoi "API" ?

### C'est Quoi apiVersion ?

**apiVersion** = La **version de l'API Kubernetes** que l'objet respecte.

### Pourquoi "API" ?

Kubernetes **expose tout via une API REST** :
- Créer un Pod → `POST /api/v1/pods`
- Lire un Deployment → `GET /apis/apps/v1/deployments`
- Modifier un Service → `PUT /api/v1/services`

Chaque **version d'API** peut avoir des champs et formats différents.

### Exemples d'apiVersion

| apiVersion | Groupe | Objet Typique |
|------------|--------|-------------|
| `v1` | Core | Pod, Service, ConfigMap, Secret |
| `apps/v1` | Apps | Deployment, ReplicaSet, StatefulSet |
| `batch/v1` | Batch | Job, CronJob |
| `rbac.authorization.k8s.io/v1` | RBAC | Role, RoleBinding |
| `networking.k8s.io/v1` | Networking | NetworkPolicy, Ingress |

### Versioning

Chaque API group a un "chemin" :

```
apiVersion: v1
  → /api/v1/

apiVersion: apps/v1
  → /apis/apps/v1/

apiVersion: rbac.authorization.k8s.io/v1
  → /apis/rbac.authorization.k8s.io/v1/
```

### Quand ça Change

Kubernetes a **plusieurs versions d'API actives** :

```
Kubernetes 1.25
  ├─ apps/v1 (stable)
  ├─ apps/v1beta1 (deprecated)
  └─ apps/v1alpha1 (removed)

Kubernetes 1.26
  ├─ apps/v1 (stable)
  └─ apps/v1beta1 (deprecated)

Kubernetes 1.27
  ├─ apps/v1 (stable)
```

### Pour Votre Projet

Toujours utiliser la **version stable** :
- ✓ `apiVersion: v1` (stable)
- ✓ `apiVersion: apps/v1` (stable)
- ✗ `apiVersion: apps/v1beta1` (deprecated)

---

## Q16. Namespaces ?

### Qu'est-ce que c'est ?

**Namespace** = Un **isolement logique** au sein d'un cluster.

```
┌──────────────────────────────────────────┐
│         Cluster Kubernetes               │
├──────────────┬──────────────┬────────────┤
│  Namespace   │  Namespace   │ Namespace  │
│  default     │  production  │ kube-sys   │
│              │              │            │
│ Pod1, SA1    │ Pod10, SA10   │ Pod20      │
│ SA2, RB1     │ PVC20, RB2    │ etcd, SA20 │
│ Config1      │ Secrets1      │ Ingress    │
└──────────────┴──────────────┴────────────┘
```

### Namespaces par Défaut

| Namespace | Rôle |
|-----------|------|
| `default` | Où vos Pods vont par défaut |
| `kube-system` | Composants Kubernetes (etcd, API Server, etc.) |
| `kube-public` | Données publiques |
| `kube-node-lease` | Leases pour les nœuds |

### Créer un Namespace

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: production
```

### Isolement via Namespace

```
Vous créez 2 Pods avec le même nom, dans des namespaces différents
  ├─ Pod "api" dans namespace "production"
  └─ Pod "api" dans namespace "staging"

Résultat : Pas de conflit! Ils sont séparés.
```

### RBAC et Namespaces

```yaml
# Role : valable seulement dans "production"
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  namespace: production  # Important!
  name: developer
rules:
- apiGroups: [""]
  resources: ["pods"]
  verbs: ["get", "list"]
```

Alice a accès aux Pods de "production", **pas** de "default".

### NetworkPolicy et Namespaces

Par défaut, Pods de namespaces différents **peuvent se parler** (sur le réseau).

Pour isoler le réseau :

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  namespace: production
  name: deny-from-other-namespaces
spec:
  podSelector: {}
  policyTypes:
  - Ingress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          name: production
```

Résultat : Seuls les Pods de "production" peuvent accéder aux autres Pods de "production".

### ResourceQuota par Namespace

Limiter la consommation :

```yaml
apiVersion: v1
kind: ResourceQuota
metadata:
  namespace: production
spec:
  hard:
    requests.cpu: "10"
    requests.memory: "20Gi"
    pods: "100"
    services: "10"
```

Résultat : Au maximum 100 Pods dans "production".

### Pour Votre Projet

Vous allez probablement avoir :
```
├─ kube-system (Kubernetes lui-même)
├─ default (ou ne pas utiliser)
├─ production (votre app)
└─ monitoring (Prometheus, Grafana)
```

---

## Q17. Où Sont Stockés les RoleBindings et ClusterRoleBindings ?

### Réponse Courte

**Dans etcd**, comme tous les objets Kubernetes.

### Chemin dans etcd

```
/kubernetes.io/rolebindings/default/my-rolebinding
/kubernetes.io/clusterrolebindings/my-clusterrolebinding
```

### Format Stocké

```yaml
# Ce que vous écrivez :
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  namespace: default
  name: my-rolebinding
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: my-role
subjects:
- kind: User
  name: alice

# Ce qui est stocké dans etcd :
{
  "apiVersion": "rbac.authorization.k8s.io/v1",
  "kind": "RoleBinding",
  "metadata": {
    "namespace": "default",
    "name": "my-rolebinding",
    "uid": "abc123",
    "resourceVersion": "12345"
  },
  "roleRef": { ... },
  "subjects": [ ... ]
}
```

### Quand Ils Sont Lus

Quand vous faites `kubectl apply` :

```
1. API Server reçoit votre requête

2. API Server cherche les RoleBindings/ClusterRoleBindings
   └─ Consulte etcd : "Trouve-moi tous les bindings pour 'alice'"
   └─ Applique les Roles/ClusterRoles associés

3. Contrôle RBAC

4. Accepte ou refuse la requête
```

### Accéder Directement

```bash
# Lister tous les RoleBindings dans le namespace 'default'
kubectl get rolebindings -n default

# Voir les détails
kubectl describe rolebinding my-rolebinding -n default

# Éditer
kubectl edit rolebinding my-rolebinding -n default
```

Sous le capot :

```
kubectl query API Server
API Server query etcd
etcd returns RoleBinding object
API Server returns to kubectl
```

---

## Q18. Qu'est-ce qu'un Webhook ?

### Définition

**Webhook** = Une **URL HTTP** que Kubernetes **appelle** pour vous poser une question.

"Hé, j'ai une requête, c'est OK ?" → "Webhook, dis-moi si c'est bon!"

### Analogie

Vous avez une maison avec un portier.

- **Webhook** = Vous appelez un ami : "Est-ce que je laisse entrer ce livreur ?"
- Votre ami répond : "Oui, tu peux le laisser entrer" ou "Non, refuse!"

### Où Les Webhooks Sont Utilisés

#### 1. Validating Webhooks (Refusent)

```
Requête
  ↓
API Server appelle : POST https://my-validator/validate
Body : {Pod spec}

Votre serveur répond :
{
  "allowed": true    // Ou false pour refuser
  "message": "OK"
}

API Server : Si allowed=false → Refuse la requête
```

#### 2. Mutating Webhooks (Modifient)

```
Requête
  ↓
API Server appelle : POST https://my-mutator/mutate
Body : {Pod spec}

Votre serveur répond :
{
  "allowed": true,
  "patch": [
    {"op": "add", "path": "/spec/labels/injected", "value": "true"}
  ]
}

API Server applique le patch, puis continue
```

### Exemple Concret: Validating Webhook

**Vous créez un Webhook qui refuse les Pods sans label 'app'** :

```python
# Votre serveur Python
from flask import Flask, request, jsonify

app = Flask(__name__)

@app.route('/validate', methods=['POST'])
def validate():
    pod_spec = request.json['request']['object']
    
    if 'app' not in pod_spec['metadata'].get('labels', {}):
        return jsonify({
            "allowed": False,
            "message": "Tous les Pods doivent avoir un label 'app'"
        })
    
    return jsonify({"allowed": True})
```

**Enregistrer le webhook** :

```yaml
apiVersion: admissionregistration.k8s.io/v1
kind: ValidatingWebhookConfiguration
metadata:
  name: require-app-label
webhooks:
- name: validator.example.com
  clientConfig:
    service:
      name: my-validator
      namespace: default
      path: "/validate"
  rules:
  - operations: ["CREATE"]
    apiGroups: [""]
    apiVersions: ["v1"]
    resources: ["pods"]
```

**Résultat** :

```bash
# Vous essayez de créer un Pod sans label 'app'
kubectl apply -f pod-no-label.yaml
# Error from server (Forbidden): error when creating "pod.yaml":
# admission webhook "validator.example.com" denied the request:
# Tous les Pods doivent avoir un label 'app'

# Vous créez un Pod avec label 'app'
kubectl apply -f pod-with-label.yaml
# Pod created successfully ✓
```

### Chaîne de Webhooks

Vous pouvez avoir **plusieurs webhooks** :

```
Requête
  ├─ Mutating Webhook 1 : Ajoute un label
  ├─ Mutating Webhook 2 : Ajoute une annotation
  ├─ Validating Webhook 1 : Vérifie l'image
  ├─ Validating Webhook 2 : Vérifie les ressources
  └─ Si tout OK → etcd
```

### Cas d'Usage Courants

- **Injection de sidecars** (proxy réseau, logging)
- **Validation personnalisée** (security policies)
- **Mutation automatique** (labels, annotations)
- **Intégration avec des systèmes externes** (secrets, config)

---

## Q19. 1 Replica = 3 Pods Automatiquement ? 3 Replicas = 9 Pods ?

### Réponse Courte

**NON.** C'est une confusion courante!

### Clarification

| Objet | Replicas | Pods Créés |
|-------|----------|-----------|
| Deployment avec replicas: 1 | 1 | 1 Pod |
| Deployment avec replicas: 3 | 3 | 3 Pods |
| Deployment avec replicas: 5 | 5 | 5 Pods |

### Pourquoi Vous Pensiez 3 Pods pour 1 Replica ?

Peut-être confondez-vous avec les **éléments internes** :

```
1 Deployment
  └─ 1 ReplicaSet
    └─ 1 Pod (réplica)
    
3 Replicas
  └─ 1 ReplicaSet
    ├─ Pod 1
    ├─ Pod 2
    └─ Pod 3 (3 pods, pas 9)
```

### Exemple Concret

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: nginx
spec:
  replicas: 3  # Crée 3 Pods
  selector:
    matchLabels:
      app: nginx
  template:
    ...
```

Résultat :

```bash
kubectl get pods
NAME                   READY   STATUS
nginx-5d4f7b-abc       1/1     Running
nginx-5d4f7b-def       1/1     Running
nginx-5d4f7b-ghi       1/1     Running

# 3 Pods au total, pas 9
```

### Peut-être Pensez-Vous à la Réplication Réseau ?

Certains systèmes créent des **copies réseau** (high availability) :
- Réplica 1 sur nœud A
- Réplica 1 sur nœud B (copie pour HA)
- Réplica 1 sur nœud C (copie pour HA)

Mais Kubernetes ne fait pas ça par défaut.

---

## Q20. Les Controllers Évoluent dans le Master Node ?

### Réponse Courte

**Oui.** Les controllers tournent sur le **master node (control plane)**.

### Où Exactement ?

```
Master Node (kube-1)
├─ kube-apiserver (composant)
├─ etcd (composant)
├─ kube-scheduler (composant)
└─ kube-controller-manager (composant)
   ├─ Deployment Controller (à l'intérieur)
   ├─ ReplicaSet Controller (à l'intérieur)
   ├─ Pod Controller (à l'intérieur)
   ├─ Service Controller (à l'intérieur)
   └─ ... (dizaines d'autres)
```

### Comme des Pods Statiques

Les controllers tournent comme **Pods statiques** sur le master :

```bash
# Sur le master node
ls /etc/kubernetes/manifests/

# Résultat :
# kube-apiserver.yaml
# kube-controller-manager.yaml
# kube-scheduler.yaml
# etcd.yaml
```

Quand le kubelet du master démarre, il lit ces fichiers YAML et lance les composants.

### Ils Observent etcd

Depuis le master node :

```
Controllers
  ├─ Deployment Controller
  │   └─ Observe etcd via watch
  │   └─ Voit un Deployment créé
  │   └─ Crée un ReplicaSet
  │
  ├─ Scheduler
  │   └─ Observe etcd via watch
  │   └─ Voit un Pod sans nœud
  │   └─ L'assigne à worker-1
  │
  └─ Node Controller
      └─ Observe etcd via watch
      └─ Voit worker-1 notReady
      └─ Évince les Pods
```

### Pour Votre Projet

**Master Node (kube-1)** :
```
┌────────────────────────────────────┐
│ Control Plane Components           │
│ ├─ API Server                      │
│ ├─ etcd                            │
│ ├─ kube-controller-manager         │
│ └─ kube-scheduler                  │
│                                    │
│ Aussi :                            │
│ ├─ kubelet                         │
│ ├─ kube-proxy                      │
│ └─ container runtime               │
└────────────────────────────────────┘
```

Les controllers sont **fermement couplés** au master node.

---

## Q21. Les Pods Sont Créés Puis Assignés à un Worker ?

### Réponse Courte

**OUI.** C'est exactement ça.

### Flux Complet

```
T0: Vous créez un Deployment
    └─ etcd : Deployment enregistré

T1: Deployment Controller observe
    └─ Crée un ReplicaSet
    └─ etcd : ReplicaSet enregistré avec replicas: 3

T2: ReplicaSet Controller observe
    └─ Crée 3 Pods (pas encore assignés)
    └─ etcd : 
       Pod1 : nodeName = null
       Pod2 : nodeName = null
       Pod3 : nodeName = null

T3: Scheduler observe
    └─ Voit les Pods sans nœud
    ├─ Analyse les nœuds
    ├─ Choisit worker-1, worker-2, worker-1
    └─ etcd :
       Pod1 : nodeName = worker-1
       Pod2 : nodeName = worker-2
       Pod3 : nodeName = worker-1

T4: kubelet sur worker-1 observe
    └─ Voit Pod1 et Pod3 assignés à lui
    ├─ Lance les conteneurs
    └─ etcd : 
       Pod1 : phase = Running
       Pod3 : phase = Running

T5: kubelet sur worker-2 observe
    └─ Voit Pod2 assigné à lui
    ├─ Lance le conteneur
    └─ etcd : 
       Pod2 : phase = Running
```

### Graphiquement

```
T0          Deployment créé
T1          ReplicaSet créé
T2  ┌───┐   Pod1, Pod2, Pod3 créés (nodeName = null)
T3  │   ├→ Scheduler assigne les Pods
T4  │   ├→ kubelet lance les conteneurs
T5  └───┘   Pods en Running

  Temps
   →
```

### Pour Votre Compréhension

**Ordre d'événements** :
1. **Création** : Le Pod existe dans etcd (sans nœud)
2. **Assignement** : Le Scheduler le lie à un nœud
3. **Exécution** : Le kubelet le lance

---

## Q22. ClusterIP ? Différents accessModes ?

### ClusterIP

**ClusterIP** = Le type de Service par défaut.

C'est une **IP virtuelle interne au cluster** que personne dehors ne peut atteindre.

#### Exemple

```yaml
apiVersion: v1
kind: Service
metadata:
  name: my-app
spec:
  type: ClusterIP  # Par défaut
  selector:
    app: my-app
  ports:
  - port: 80
    targetPort: 8080
```

Résultat :

```
Service IP : 10.1.0.5 (virtuelle, interne seulement)

Utilisable depuis le cluster :
  ✓ Autres Pods peuvent accéder via 10.1.0.5:80
  
Utilisable de dehors :
  ✗ Non accessible depuis Internet

Utilisation :
  Pod A → curl http://my-app:80 → Routé vers Pod B, C, D (Pods du Service)
```

### Autres Types de Services

| Type | Accès |
|------|-------|
| **ClusterIP** | Interne seulement |
| **NodePort** | Externe via port ouvert sur les nœuds |
| **LoadBalancer** | Externe via load balancer cloud |
| **ExternalName** | DNS alias vers un service externe |

### accessModes (pour PersistentVolumes)

**accessModes** = Comment le volume peut être accédé.

| Mode | Signification |
|------|---------------|
| **ReadWriteOnce (RWO)** | 1 nœud, lecture-écriture |
| **ReadOnlyMany (ROX)** | Plusieurs nœuds, lecture seulement |
| **ReadWriteMany (RWX)** | Plusieurs nœuds, lecture-écriture |

#### Exemple

```yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: my-pv
spec:
  capacity:
    storage: 10Gi
  accessModes:
  - ReadWriteOnce  # Un Pod peut l'écrire à la fois
  nfs:
    server: nfs.example.com
    path: "/exports/my-pv"
```

### Limitations d'Accès

```
ReadWriteOnce (RWO)
  ├─ Pod sur worker-1 peut lire et écrire
  └─ Pod sur worker-2 ne peut pas accéder (en même temps)

ReadOnlyMany (ROX)
  ├─ Pod sur worker-1 peut lire
  └─ Pod sur worker-2 peut lire (au même moment)

ReadWriteMany (RWX)
  ├─ Pod sur worker-1 peut lire et écrire
  ├─ Pod sur worker-2 peut lire et écrire
  └─ Nécessite un volume partagé (NFS, etc.)
```

### Support par Type de Stockage

| Stockage | RWO | ROX | RWX |
|----------|-----|-----|-----|
| **Disque Local** | ✓ | ✗ | ✗ |
| **NFS** | ✓ | ✓ | ✓ |
| **EBS (AWS)** | ✓ | ✗ | ✗ |
| **EFS (AWS)** | ✓ | ✓ | ✓ |
| **GCE PD** | ✓ | ✗ | ✗ |

### Pour Votre Projet

Vous allez utiliser **EFS** (Elastic File System AWS) avec **RWX** pour :
- Permettre à plusieurs Pods d'accéder aux mêmes données
- Partage de configuration, logs, databases

---

## Q23. C'est Quoi `nfs: server: nfs-server.example.com path: "/exports/pv-1"` ?

### Décomposition

```yaml
nfs:
  server: nfs-server.example.com    # 1. Adresse du serveur NFS
  path: "/exports/pv-1"             # 2. Chemin du partage
```

### NFS = Network File System

**NFS** = Un protocole pour **partager des dossiers via le réseau**.

Comme monter un disque réseau sur votre ordinateur.

### Comment ça Fonctionne

#### 1. Serveur NFS

Quelque part sur le réseau, un serveur NFS publie un dossier :

```
Serveur NFS (IP 10.0.0.50)
  └─ Partage : /exports/pv-1
    ├─ data.txt
    ├─ config.yml
    └─ logs/
```

#### 2. Client NFS (nœud Kubernetes)

Chaque nœud Kubernetes **monte** ce dossier :

```
Nœud worker-1
  └─ Montage NFS de 10.0.0.50:/exports/pv-1
    ├─ Accessible à /var/lib/kubelet/pods/.../volume
    └─ Les Pods voient le contenu
```

#### 3. Pod Accède au Stockage

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: app
spec:
  containers:
  - name: app
    image: my-app:1.0
    volumeMounts:
    - name: data
      mountPath: /data
  volumes:
  - name: data
    nfs:
      server: nfs-server.example.com
      path: /exports/pv-1
```

**À l'intérieur du Pod** :
```
/data/ → Pointé vers NFS server:/exports/pv-1
```

### Pour Votre Projet

**Architecture** :

```
┌─────────────────────────┐
│   AWS EFS               │  ← Stockage partagé réseau
│   (équivalent NFS)      │
└──────────┬──────────────┘
           │ Mounted on all workers
    ┌──────┴─────┐
    ▼            ▼
┌──────────┐  ┌──────────┐
│ worker-1 │  │ worker-2 │
│ Pods     │  │ Pods     │
└──────────┘  └──────────┘
```

Tous les Pods peuvent lire/écrire dans EFS.

---

## Q24. C'est Quoi apiVersion pour les Objets K8s ?

Déjà répondu en Q15.

**Résumé** :
- **apiVersion** = Version de l'API Kubernetes
- Exemples : `v1`, `apps/v1`, `batch/v1`, `rbac.authorization.k8s.io/v1`
- Toujours utiliser les versions **stables** (v1, pas v1alpha1 ou v1beta1)

---

## Q25. StatefulSet et DaemonSet ?

### StatefulSet

**StatefulSet** = Pods **ordonnées, nommées, avec identité stable**.

#### Différence avec Deployment

| Aspect | Deployment | StatefulSet |
|--------|-----------|------------|
| **Noms Pods** | Aléatoires (nginx-5d4f7b-abc) | Ordonnées (nginx-0, nginx-1, nginx-2) |
| **Identité** | Éphémère | Stable |
| **Ordre de création** | Parallèle (tous à la fois) | Séquentiel |
| **Stockage** | Partagé | PVC individuel par Pod |
| **Utilisation** | Stateless (web, cache) | Stateful (DB, cache clusterisé) |

#### Exemple : Base de Données

```yaml
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: postgresql
spec:
  replicas: 3
  serviceName: postgresql  # Headless service
  selector:
    matchLabels:
      app: postgresql
  template:
    metadata:
      labels:
        app: postgresql
    spec:
      containers:
      - name: postgresql
        image: postgresql:13
        ports:
        - containerPort: 5432
        volumeMounts:
        - name: data
          mountPath: /var/lib/postgresql
  volumeClaimTemplates:
  - metadata:
      name: data
    spec:
      accessModes: ["ReadWriteOnce"]
      resources:
        requests:
          storage: 10Gi
```

**Résultat** :

```
StatefulSet créé : postgresql
  └─ Pod 0 : postgresql-0 (IP stable, PVC data-postgresql-0)
  └─ Pod 1 : postgresql-1 (IP stable, PVC data-postgresql-1)
  └─ Pod 2 : postgresql-2 (IP stable, PVC data-postgresql-2)

Headless Service : postgresql
  └─ postgresql-0.postgresql.default.svc.cluster.local
  └─ postgresql-1.postgresql.default.svc.cluster.local
  └─ postgresql-2.postgresql.default.svc.cluster.local
```

Chaque Pod a son propre nom DNS et son propre stockage.

### DaemonSet

**DaemonSet** = Un Pod sur **CHAQUE nœud**.

#### Utilisation

```
Cluster avec 5 nœuds

DaemonSet : logging-agent
  └─ Pod sur worker-1 (logs)
  └─ Pod sur worker-2 (logs)
  └─ Pod sur worker-3 (logs)
  └─ Pod sur worker-4 (logs)
  └─ Pod sur master (logs)

Total : 5 Pods (1 par nœud)
```

#### Exemple : Monitoring

```yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: node-exporter
spec:
  selector:
    matchLabels:
      app: node-exporter
  template:
    metadata:
      labels:
        app: node-exporter
    spec:
      containers:
      - name: node-exporter
        image: prom/node-exporter:latest
        ports:
        - containerPort: 9100
```

**Résultat** :
- 1 node-exporter sur chaque nœud
- Chacun rapporte les métriques du nœud (CPU, RAM, disque)
- Prometheus les scrape

### Cas d'Usage Courants

**DaemonSet** :
- Monitoring (node-exporter, Prometheus)
- Logging (Fluentd, Logstash)
- Réseau (Calico, Weave)
- Stockage (local persistent volumes)

**StatefulSet** :
- Bases de données (PostgreSQL, MySQL, MongoDB)
- Caches distribués (Redis, Memcached)
- Message queues (RabbitMQ, Kafka)
- Coordinations (Consul, etcd)

---

## Q26. Où Est Stocké le Container Runtime ? Sur Chaque Node ?

### Réponse Courte

**OUI.** Le container runtime s'installe sur **chaque nœud** (master et workers).

### Architecture

```
┌─────────────────────────────┐
│       Master Node           │
├─────────────────────────────┤
│ Container Runtime           │ ← Docker, containerd, CRI-O
│ (pour les Pods système)     │
└─────────────────────────────┘

┌─────────────────────────────┐  ┌──────────────────────────┐
│      Worker Node 1          │  │    Worker Node 2         │
├─────────────────────────────┤  ├──────────────────────────┤
│ Container Runtime           │  │ Container Runtime        │
│ (pour les Pods app)         │  │ (pour les Pods app)      │
│ - Docker/containerd         │  │ - Docker/containerd      │
│ - Lance les conteneurs      │  │ - Lance les conteneurs   │
└─────────────────────────────┘  └──────────────────────────┘
```

### Comment ça Marche

#### 1. Installation

Sur chaque nœud, avant de démarrer Kubernetes :

```bash
# Installer Docker/containerd
apt-get install docker.io
systemctl start docker
systemctl enable docker
```

#### 2. Intégration kubelet ↔ Container Runtime

kubelet **parle au container runtime** via une interface standard : **CRI (Container Runtime Interface)**.

```
kubelet
  ├─ "Lance ce conteneur"
  ├─ Appelle CRI → "dockerd" ou "containerd"
  └─ Container Runtime crée et lance le conteneur
```

#### 3. Niveaux d'Indirection

```
kubelet (composant Kubernetes)
  ↓ via CRI (Container Runtime Interface)
container runtime (dockerd, containerd, CRI-O)
  ↓ via OCI (Open Container Initiative)
Conteneur réel (processus isolé)
```

### Pourquoi sur Chaque Nœud ?

**Besoin** : Lancer des conteneurs localement sur chaque nœud.

Si le container runtime était centralisé :
- ✗ Un seul point de défaillance
- ✗ Pas de persistance locale
- ✗ Overhead réseau énorme

Donc chaque nœud a son propre runtime.

### Container Runtimes Courants

| Runtime | Type | Utilisation |
|---------|------|------------|
| **Docker** | Complet | Production, facile |
| **containerd** | Léger | Production, minimaliste |
| **CRI-O** | Minimal | Production, très lean |
| **Podman** | Sans daemon | Développement |

Pour Kubernetes, **Docker** et **containerd** sont les plus courants.

### Pour Votre Projet

Vous allez installer **Docker** ou **containerd** sur :
- ✓ Master (kube-1)
- ✓ Worker-1 (kube-2)
- ✓ Worker-2 (kube-3)

Avec Ansible :

```yaml
- name: Install Docker
  apt:
    name: docker.io
    state: present
- name: Start Docker
  systemd:
    name: docker
    state: started
    enabled: yes
```

---

## Résumé des Réponses

| Question | Clé |
|----------|-----|
| Q1 | CNI = plugin réseau qui relie les Pods |
| Q2 | Vous pouvez avoir 1 master + N workers |
| Q3 | systemd = gestionnaire de services Linux |
| Q4 | Modèle OSI = 7 couches réseau |
| Q5 | Scheduler décide OÙ, kubelet exécute |
| Q6 | FIFO = order, ACID = garanties BD |
| Q7 | gRPC = protocole binaire rapide |
| Q8 | ConfigMap = config, Secret = sensible |
| Q9 | Deployment = crée Pods, Service = les expose |
| Q10 | Nœuds ont des conditions (Ready, MemoryPressure, etc.) |
| Q11 | Role/RoleBinding = namespace, ClusterRole/CRB = cluster |
| Q12 | Lease = "location" pour l'élection de leader |
| Q13 | Admission = valider/muter les requêtes |
| Q14 | ReplicaSet = maintient N copies |
| Q15 | apiVersion = version de l'API Kubernetes |
| Q16 | Namespace = isolement logique |
| Q17 | RoleBindings stockés dans etcd |
| Q18 | Webhook = URL HTTP que Kubernetes appelle |
| Q19 | 3 replicas = 3 Pods (pas 9!) |
| Q20 | Controllers tournent sur master node |
| Q21 | Pods créés → assignés au nœud → lancés |
| Q22 | ClusterIP = IP interne, accessModes = lecture/écriture |
| Q23 | NFS = stockage réseau partagé |
| Q24 | Voir Q15 |
| Q25 | StatefulSet = ordered/identity, DaemonSet = 1 par nœud |
| Q26 | Container runtime sur chaque nœud |
| Q27 | À vous! |

---

**Vous avez des questions supplémentaires ? Posez-les!** 📖
