# Objets Kubernetes et Controllers

## 1. Qu'est-ce qu'un Objet Kubernetes ?

### Structure Universelle

**Tous les objets Kubernetes** ont la même structure :

```yaml
apiVersion: v1              # Version de l'API
kind: Pod                   # Type d'objet (Pod, Service, Deployment, etc.)
metadata:                   # Métadonnées (nom, namespace, labels, etc.)
  name: my-pod
  namespace: default
  labels:
    app: my-app
  annotations:
    description: "Mon application"
spec:                       # Spécification (ce que vous désirez)
  containers:
  - name: my-container
    image: my-image:1.0
status:                     # Statut (état réel, complété par Kubernetes)
  phase: Running
  startTime: 2024-01-15T10:00:00Z
```

### Les 4 Parties

| Partie | Rôle | Qui le Remplit |
|--------|------|-----------------|
| `apiVersion` + `kind` | Identifie le type d'objet | Vous |
| `metadata` | Nom, namespace, labels, annotations | Vous |
| `spec` | **L'état DÉSIRÉ** (ce que vous demandez) | Vous |
| `status` | **L'état RÉEL** (ce qui existe vraiment) | Kubernetes |

### Exemple : Votre Demande vs Réalité

```yaml
# Ce que vous spécifiez (spec) :
spec:
  replicas: 3
  template:
    spec:
      containers:
      - image: my-app:1.0

# Ce que Kubernetes rapporte (status) :
status:
  desiredReplicas: 3
  updatedReplicas: 2
  readyReplicas: 2
  availableReplicas: 2
```

Traduction : Vous en demandez 3, mais seulement 2 tournent pour le moment.

---

## 2. Hiérarchie des Objets (Ownership)

### Deployment vs ReplicaSet vs Pod

C'est **très important** de comprendre cette hiérarchie.

```
┌────────────────────────────────┐
│ Deployment "my-app"            │  ← Vous créez celui-ci
│ (1 replica = 3 pods)           │
└──────────────┬─────────────────┘
               │ "owns"
               ▼
┌────────────────────────────────┐
│ ReplicaSet "my-app-5d4f7b"     │  ← Créé automatiquement
│ (3 replicas = 3 pods)          │
└──────────────┬─────────────────┘
               │ "owns"
         ┌─────┼─────┐
         ▼     ▼     ▼
       Pod1  Pod2  Pod3  ← Créés automatiquement
```

### Qu'est-ce qu'un ReplicaSet ?

Un **ReplicaSet** est un objet Kubernetes qui dit :
- "Je veux **N copies** de ce template de Pod"
- "Si un Pod crash, créen un nouveau pour garder N copies"

### Deployment vs ReplicaSet

**ReplicaSet** : "Maintiens N copies en vie"

**Deployment** : "Maintiens N copies en vie + gère les mises à jour"

```yaml
# Deployment
apiVersion: apps/v1
kind: Deployment
metadata:
  name: my-app
spec:
  replicas: 3
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxUnavailable: 1
      maxSurge: 1
  selector:
    matchLabels:
      app: my-app
  template:
    metadata:
      labels:
        app: my-app
    spec:
      containers:
      - name: app
        image: my-app:1.0
```

Quand vous changez l'image `1.0` → `1.1` :
1. Deployment crée un **nouveau** ReplicaSet avec l'image 1.1
2. Nouveau ReplicaSet crée des nouveaux Pods avec l'image 1.1
3. Ancien ReplicaSet réduit ses Pods petit à petit
4. Résultat : Déploiement sans downtime (rolling update)

---

## 3. Est-ce qu'il y a Un Controller par Objet Kubernetes ?

### Courte Réponse

**Non.** Un seul controller gère souvent plusieurs types d'objets.

### Les Principaux Controllers

| Controller | Gère | Rôle |
|-----------|------|------|
| **Deployment Controller** | Deployments | Crée les ReplicaSets |
| **ReplicaSet Controller** | ReplicaSets, Pods | Crée/supprime les Pods pour atteindre le nombre de replicas |
| **Scheduler** | Pods non-assignés | Décide quel nœud exécute chaque Pod |
| **kubelet** | Pods sur un nœud | Lance les conteneurs, rapporte l'état |
| **Service Controller** | Services | Crée des EndpointSlices (découverte de service) |
| **Endpoint Controller** | Services, Pods | Relie les Services aux Pods |
| **Node Controller** | Nodes | Vérifie la santé des nœuds, évince les Pods si un nœud meurt |
| **Stateful­Set Controller** | StatefulSets | Crée des Pods ordonnées, nommées, avec stockage |
| **DaemonSet Controller** | DaemonSets | Lance un Pod sur **chaque** nœud |
| **Job Controller** | Jobs | Lance des Pods une fois, attend la fin |
| **CronJob Controller** | CronJobs | Crée des Jobs selon un schedule |

### Exemple: Deployment Controller Work

```
1. Deployment Controller observe etcd
   └─ Voit un Deployment "my-app" avec replicas: 3
   ├─ Cherche les ReplicaSets possédés par ce Deployment
   ├─ Trouve 1 ReplicaSet existant pour la version actuelle
   └─ Applique la spec du Deployment au ReplicaSet

2. ReplicaSet Controller observe etcd
   └─ Voit un ReplicaSet avec replicas: 3
   ├─ Compte les Pods actuels : 2
   ├─ Il en manque 1 → Crée un Pod
   └─ Rapporte : "currentReplicas: 2, readyReplicas: 2, desiredReplicas: 3"

3. Scheduler observe etcd
   └─ Voit un Pod créé (pas d'assignement de nœud)
   ├─ Cherche un nœud avec assez de ressources
   └─ Assigne le Pod à worker-1

4. kubelet sur worker-1 observe etcd
   └─ Voit un Pod assigné à son nœud
   ├─ Dit au container runtime : "Lance ce conteneur"
   └─ Rapporte : "phase: Running"
```

---

## 4. Course des Controllers: Qui est le "Boss" ?

### Il n'y a Pas de Boss, Juste de la Coordination

Tous les controllers regardent etcd et réagissent indépendamment.

**Résultat** : Une **cascade d'actions** :

```
Deployment spec change → ReplicaSet change → Pods changent
```

Mais c'est pas séquentiel. Les controllers font marcher ça **en parallèle**:

```
Timeline :
T0:  kubectl apply new-image
T1:  Deployment Controller voit le changement
     └─ Crée un nouveau ReplicaSet
T2:  ReplicaSet Controller (nouveau) voit son ReplicaSet
     └─ Crée des Pods
     Scheduler voit les Pods
     └─ Les assigne à des nœuds
T3:  kubelet lance les conteneurs
T4:  Pods rapportent "Running"
T5:  Deployment Controller voit que le nouveau RS a assez de replicas
     └─ Réduit l'ancien ReplicaSet
T6:  ReplicaSet Controller (ancien) voit la diminution
     └─ Supprime les Pods
```

---

## 5. Boucle de Réconciliation: Le Pattern Fondamental

### Pseudocode d'un Controller

Chaque controller tourne en boucle infinie :

```python
while True:
    # 1. Attendre une notification
    #    (ou vérifier périodiquement)
    event = await watch_etcd(resource_type)
    
    # 2. Lire l'état désiré
    desired = etcd.get(resource_name)
    
    # 3. Lire l'état réel
    actual = get_current_state()
    
    # 4. Si différent, prendre des actions
    if desired != actual:
        take_action(desired, actual)
        # Exemple : créer un Pod, supprimer un nœud, etc.
    
    # 5. Rapporter l'état
    etcd.update(resource_name + ".status", actual)
```

### Exemple Concret: ReplicaSet Controller

```python
def reconcile_replica_set(rs_name):
    # Lire la spec
    desired_replicas = etcd[f"replicasets/{rs_name}"].spec.replicas
    
    # Lire l'état actuel
    current_pods = etcd.list("pods", selector=rs_selector)
    current_count = len(current_pods)
    
    # Réconcilier
    if current_count < desired_replicas:
        for i in range(desired_replicas - current_count):
            etcd.create("pods", generate_pod_spec())
    elif current_count > desired_replicas:
        excess = current_count - desired_replicas
        for pod in current_pods[-excess:]:
            etcd.delete(f"pods/{pod.name}")
    
    # Rapporter l'état
    etcd.update(f"replicasets/{rs_name}.status", {
        "replicas": current_count,
        "readyReplicas": count_ready_pods(current_pods)
    })
```

### Idempotence: Le Secret

Les controllers doivent être **idempotents**.

Si vous appelez reconcile() 100 fois avec le même état désiré:
- 1ère fois : Crée 3 Pods
- 2e fois : Voit 3 Pods existent, ne fait rien
- 3e fois : Voit 3 Pods existent, ne fait rien
- ...

C'est pas grave si un controller tourne plusieurs fois.

---

## 6. Les Autres Types d'Objets Importants

### Service

Découverte de service + load-balancing :

```yaml
apiVersion: v1
kind: Service
metadata:
  name: my-app-svc
spec:
  selector:
    app: my-app
  ports:
  - port: 80
    targetPort: 8080
  type: ClusterIP
```

Traduction :
- "Route le trafic port 80 vers tous les Pods avec label `app: my-app` sur le port 8080"
- "Affecte une IP virtuelle à ce Service"

### Configmap

Stocker de la configuration :

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: app-config
data:
  database_host: "postgres.default.svc.cluster.local"
  debug: "true"
```

### Secret

Stocker des données sensibles (encodées en base64, pas chiffrées par défaut) :

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: db-creds
type: Opaque
data:
  username: YWRtaW4=        # base64 pour "admin"
  password: cGFzc3dvcmQx=  # base64 pour "password1"
```

### PersistentVolume (PV)

Stockage physique dans le cluster :

```yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: pv-1
spec:
  capacity:
    storage: 10Gi
  accessModes:
  - ReadWriteOnce
  nfs:
    server: nfs-server.example.com
    path: "/exports/pv-1"
```

### PersistentVolumeClaim (PVC)

Demande de stockage depuis un Pod :

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pvc-1
spec:
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 10Gi
```

---

## 6. FAQ: Questions Courantes sur les Objets K8s

### apiVersion c'est Quoi Exactement ?

**apiVersion** = La **version de l'API Kubernetes** que l'objet respecte.

Kubernetes **expose tout via une API REST** :
- Créer un Pod → `POST /api/v1/pods`
- Lire un Deployment → `GET /apis/apps/v1/deployments`
- Modifier un Service → `PUT /api/v1/services`

**Exemples** : `v1`, `apps/v1`, `batch/v1`, `rbac.authorization.k8s.io/v1`

**Règle** : Toujours utiliser les versions **STABLES** (`v1`, `apps/v1`), pas `v1alpha1` ou `v1beta1`.

### Qu'est-ce que les Namespaces ?

**Namespace** = **Isolement logique** au sein d'un cluster.

Vous pouvez créer 2 Pods avec le même nom dans des namespaces différents (pas de conflit).

**Namespaces par défaut** : `default`, `kube-system`, `kube-public`, `kube-node-lease`

### ConfigMaps vs Secrets ?

| Aspect | ConfigMap | Secret |
|--------|-----------|--------|
| **But** | Config non-sensible | Données sensibles |
| **Exemple** | Urls, variables | Mots de passe, tokens |
| **Encodage** | Clair | Base64 (⚠️ pas chiffré!) |

### ReplicaSet : C'est Quoi ?

**ReplicaSet** = "Je veux N copies de ce template qui tournent toujours"

- Si un Pod tombe → réplicaset en crée un nouveau
- Différent du Deployment : ReplicaSet ne gère PAS les rolling updates

### 1 Replica = 3 Pods ?

**NON !** `replicas: 3` = **3 Pods**, pas 9.

### Services vs Deployments ?

| Aspect | Deployment | Service |
|--------|-----------|---------|
| **Rôle** | Crée/gère Pods | Expose les Pods |
| **Crée** | Pods (3 replicas = 3 Pods) | Aucun Pod, juste routage |

**Deployment** crée les Pods. **Service** les expose via une IP stable.

### StatefulSet vs DaemonSet ?

**StatefulSet** : Pods ordonnées/nommées avec identité stable (postgres-0, postgres-1)

**DaemonSet** : 1 Pod sur **chaque** nœud (monitoring, logging)

---

## 7. Résumé

### Objets Kubernetes
- **Tous** ont : apiVersion, kind, metadata, spec, status
- **spec** = état désiré (vous le contrôlez)
- **status** = état réel (Kubernetes le remplit)

### Controllers
- **Pas un par objet**, mais des douzaines qui gèrent plusieurs types
- **Boucle infinie** : observer → comparer spec/status → prendre action → rapporter
- **Cascade** : Deployment → ReplicaSet → Pods → Nœuds

### ReplicaSet vs Deployment
- **ReplicaSet** : Maintiens N copies du template
- **Deployment** : ReplicaSet + rolling updates

### Objets Courants
- **Service** : Découverte et load-balancing
- **ConfigMap** : Configuration
- **Secret** : Données sensibles
- **PV/PVC** : Stockage persistant
- **StatefulSet** : Pods ordonnées et nommées
- **DaemonSet** : Un Pod par nœud
- **Job/CronJob** : Tâches ponctuelles ou programmées
