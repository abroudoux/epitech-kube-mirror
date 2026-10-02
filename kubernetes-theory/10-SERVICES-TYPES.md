# Services Kubernetes: Types et Détails Complets

Voir aussi :
- **Architecture** : 01-ARCHITECTURE-GLOBALE.md
- **Objets K8s** : 04-OBJETS-K8S-ET-CONTROLLERS.md

---

## Contenu

*(Intègre reponses.md Q22 et Q9)*

## 1. Résumé Rapide

| Aspect | Service | Deployment |
|--------|---------|-----------|
| **Rôle** | Exposer les Pods | Créer/manager les Pods |
| **Crée** | Pas de Pods, juste du routage | Pods (via ReplicaSet) |
| **IP** | Une IP virtuelle stable | Chaque Pod a une IP éphémère |
| **Persistance** | L'IP Service ne change jamais | L'IP Pod change à redémarrage |

### Analogie

- **Deployment** = "J'aimerais 3 copies de mon app"
- **Service** = "Accédez à ces copies via UNE adresse IP"

---

## 2. Service Types

### ClusterIP (Par défaut, Interne)

**ClusterIP** = IP virtuelle interne au cluster (pas accessible de dehors).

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

**Résultat** :
- Service IP : `10.1.0.5` (virtuelle, interne seulement)
- Utilisable depuis le cluster : ✓ Autres Pods peuvent accéder
- Utilisable de dehors : ✗ Non accessible depuis Internet

**Utilisation** :
- Communication interne entre Pods/services
- Database accessible seulement par l'app

### NodePort (Accessible via Nœuds)

**NodePort** = Ouvre un port sur **chaque nœud** du cluster.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: my-app
spec:
  type: NodePort
  selector:
    app: my-app
  ports:
  - port: 80
    targetPort: 8080
    nodePort: 30080  # Port sur chaque nœud (30000-32767)
```

**Résultat** :
- ClusterIP interne : `10.1.0.5:80`
- NodePort externe : `worker-1:30080`, `worker-2:30080`, `worker-3:30080`
- Accès : `curl http://worker-1:30080`

**Architecture** :

```
Internet
  ├─ curl http://worker-1:30080
  └─ curl http://worker-2:30080 (même service!)
       ↓ kube-proxy route vers les Pods
    ┌──────────────────────────────────┐
    │ Nœud 1 (Port 30080)              │
    │  ├─ Pod A (app, port 8080)       │
    │  └─ Pod B (app, port 8080)       │
    ├──────────────────────────────────┤
    │ Nœud 2 (Port 30080)              │
    │  └─ Pod C (app, port 8080)       │
    └──────────────────────────────────┘
```

**Avantages** :
- ✓ Facile, pas de load balancer nécessaire
- ✓ Fonctionne partout (on-prem, cloud, etc.)

**Désavantages** :
- ✗ Port >= 30000 (pas standard)
- ✗ Pas de vraie load balancing avancée

### LoadBalancer (Exposer via Cloud)

**LoadBalancer** = Utilise le load balancer cloud (AWS ELB, GCP, etc.).

```yaml
apiVersion: v1
kind: Service
metadata:
  name: my-app
spec:
  type: LoadBalancer
  selector:
    app: my-app
  ports:
  - port: 80
    targetPort: 8080
```

**Résultat sur AWS** :
- Cloud crée une ELB (Elastic Load Balancer)
- ELB assignée une IP publique : `52.123.45.67`
- Accès : `curl http://52.123.45.67`

**Architecture** :

```
Internet
  └─ curl http://52.123.45.67 (IP publique cloud)
       ↓
    AWS ELB (load balancer)
       ↓ Route vers les NodePorts
    ┌──────────────────────────────────┐
    │ Nœud 1 (NodePort auto)           │
    │  ├─ Pod A (app)                  │
    │  └─ Pod B (app)                  │
    ├──────────────────────────────────┤
    │ Nœud 2 (NodePort auto)           │
    │  └─ Pod C (app)                  │
    └──────────────────────────────────┘
```

**Avantages** :
- ✓ IP publique automatique
- ✓ Load balancing avancé (health checks, SSL offloading)
- ✓ Standard (port 80/443)

**Désavantages** :
- ✗ Cloud-only (pas de on-prem)
- ✗ Coûteux (frais load balancer)

### ExternalName (Alias DNS)

**ExternalName** = Route vers un service **externe** au cluster.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: external-db
spec:
  type: ExternalName
  externalName: mydb.example.com
  ports:
  - port: 5432
```

**Résultat** :
- Pods accèdent : `external-db.default.svc.cluster.local`
- Se résout en : `mydb.example.com`

**Utilisation** :
- Accéder à une database externe
- Accéder à une API tierce

---

## 3. Accessmodes pour PersistentVolumes

*(Intègre reponses.md Q22 - Partie PVC)*

| Mode | Signification | Utilisation |
|------|---------------|-----------|
| **ReadWriteOnce (RWO)** | 1 nœud, lecture-écriture | Disque personnel |
| **ReadOnlyMany (ROX)** | Plusieurs nœuds, lecture seulement | Shared config |
| **ReadWriteMany (RWX)** | Plusieurs nœuds, lecture-écriture | Database distribuée |

### Exemple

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
  └─ Nécessite un volume partagé (NFS, EFS)
```

### Support par Type de Stockage

| Stockage | RWO | ROX | RWX |
|----------|-----|-----|-----|
| **Disque Local** | ✓ | ✗ | ✗ |
| **NFS** | ✓ | ✓ | ✓ |
| **EBS (AWS)** | ✓ | ✗ | ✗ |
| **EFS (AWS)** | ✓ | ✓ | ✓ |
| **GCE PD** | ✓ | ✗ | ✗ |

---

## 4. Flux Complet: Deployment + Service

```
1. Créer Deployment
   └─ Crée ReplicaSet
     └─ Crée 3 Pods
        ├─ Pod1 : IP 10.0.1.5 (éphémère)
        ├─ Pod2 : IP 10.0.1.6 (éphémère)
        └─ Pod3 : IP 10.0.1.7 (éphémère)

2. Créer Service (ClusterIP)
   └─ Assigne une IP virtuelle : 10.1.0.5 (stable)
   └─ Crée des règles : 
      Si quelqu'un accède à 10.1.0.5:80
      → Route vers Pod1:8080, Pod2:8080, ou Pod3:8080

3. Utiliser le Service
   Client: curl http://10.1.0.5:80
           └─ Service route vers un des Pods (round-robin)

4. Un Pod crash
   └─ ReplicaSet le remplace (nouvelle IP Pod)
   └─ Service toujours accessible (IP stable)
```

---

## 5. Headless Services (Pour StatefulSets)

Services normaux routent le trafic. **Headless Services** disent juste "où trouver".

```yaml
apiVersion: v1
kind: Service
metadata:
  name: postgres
spec:
  clusterIP: None  # Headless!
  selector:
    app: postgres
  ports:
  - port: 5432
```

**Résultat** :
- Pas d'IP virtuelle
- DNS résout directement vers les Pods :
  - `postgres-0.postgres.default.svc.cluster.local` → IP Pod 1
  - `postgres-1.postgres.default.svc.cluster.local` → IP Pod 2

**Utilisation** :
- StatefulSets (database clusters)
- Quand vous besoin de connaître l'identité exacte du Pod

---

## Résumé Pour Votre Projet

**Vous allez utiliser** :
- **ClusterIP** : Services internes (app ↔ database)
- **Traefik Ingress** : Exposer le trafic web (remplace LoadBalancer)
- **Headless Services** : PostgreSQL StatefulSet
- **LoadBalancer** : Peut-être pour l'API (si besoin)

**Traefik remplace le besoin de LoadBalancer** pour la plupart des cas (voir cours Traefik).
