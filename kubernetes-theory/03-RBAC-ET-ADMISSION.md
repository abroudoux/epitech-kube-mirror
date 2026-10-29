# RBAC et Admission Controllers

## 1. RBAC: Autorisation dans Kubernetes

### Différence: Authentification vs Autorisation

| Concept | Définition |
|---------|-----------|
| **Authentification** | "Qui êtes-vous ?" (vérifier l'identité) |
| **Autorisation (RBAC)** | "Avez-vous le droit de faire ça ?" |

### Authentification d'Abord

Avant RBAC, l'API Server vous authentifie (vérifie que vous êtes bien celui qui prétend être) :

```
kubelet ──→ Certificat TLS ──→ API Server
            (je suis kubelet)

utilisateur ──→ Token / Certificat ──→ API Server
                (je suis alice)
```

### RBAC Ensuite

Une fois authentifié, RBAC dit :
- "Alice, tu peux créer des Pods dans le namespace 'default'" ✓
- "Alice, tu ne peux pas créer des ClusterRoles" ✗
- "Bob, tu peux tout faire" ✓

---

## 2. Les 4 Objets RBAC Fondamentaux

### 1. Role (au niveau d'un namespace)

Un **Role** définit un ensemble de permissions.

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  namespace: default
  name: pod-reader
rules:
- apiGroups: [""]
  resources: ["pods"]
  verbs: ["get", "list", "watch"]
```

Traduction :
- "Les utilisateurs avec ce rôle peuvent **get/list/watch les Pods** du namespace 'default'"
- Mais **pas créer** ni **pas supprimer** des Pods

### 2. RoleBinding

Un **RoleBinding** attache un Role à des utilisateurs.

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  namespace: default
  name: read-pods
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: pod-reader
subjects:
- kind: User
  name: alice
  apiGroup: rbac.authorization.k8s.io
- kind: Group
  name: developers
  apiGroup: rbac.authorization.k8s.io
```

Traduction :
- "Alice et tous les utilisateurs du groupe 'developers' ont le rôle 'pod-reader' dans le namespace 'default'"

### 3. ClusterRole (au niveau du cluster entier)

Comme Role, mais **couvre le cluster entier**, pas un namespace.

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: admin
rules:
- apiGroups: ["*"]
  resources: ["*"]
  verbs: ["*"]
```

Traduction :
- "Les utilisateurs avec ce rôle peuvent **tout faire partout**"

### 4. ClusterRoleBinding

Attache un ClusterRole à des utilisateurs **au niveau cluster**.

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: admin-binding
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: admin
subjects:
- kind: User
  name: alice
```

Traduction :
- "Alice a le rôle cluster-admin partout"

---

## 3. Structure d'une Rule RBAC

```yaml
rules:
- apiGroups: ["apps"]           # API group (voir plus bas)
  resources: ["deployments"]    # Type de ressource
  verbs: ["get", "list"]        # Actions possibles
  resourceNames: ["my-app"]     # (optionnel) Noms spécifiques
  namespaces: ["prod"]          # (optionnel) Namespaces
```

### Les Verbes Courants

| Verbe | Sens | Équivalent HTTP |
|-------|------|-----------------|
| `create` | Créer une ressource | POST |
| `get` | Lire une ressource | GET |
| `list` | Lister les ressources | GET /resources |
| `watch` | Regarder les changements | WebSocket |
| `update` | Modifier une ressource | PUT |
| `patch` | Modifier partiellement | PATCH |
| `delete` | Supprimer | DELETE |
| `deletecollection` | Supprimer plusieurs | DELETE /resources |

### Les API Groups

Kubernetes a plusieurs "API groups" :
- `""` (vide) : Objets coeur (Pods, Services, ConfigMaps)
- `"apps"` : Deployments, StatefulSets, DaemonSets
- `"batch"` : Jobs, CronJobs
- `"rbac.authorization.k8s.io"` : Roles, RoleBindings
- etc.

---

## 4. ⚠️ CRITIQUE : Le Pipeline Complet d'une Requête d'Écriture

### Qu'est-ce qui se passe quand vous faites `kubectl apply` ?

Quand vous tapez `kubectl apply -f pod.yaml`, voici **exactement** ce qui se passe dans l'API server, **dans cet ordre** :

```
1. kubectl envoie : POST /api/v1/namespaces/default/pods
   avec le JSON du Pod
           │
           ▼
2. ┌─────────────────────────────────────────┐
   │   AUTHENTICATION (Authentification)     │
   │  "Êtes-vous vraiment celui-là ?"        │
   │  Vérifie votre certificat TLS / Token   │
   └─────────────────────────────────────────┘
   Si ✗ → Erreur 403 Forbidden
   Si ✓ → Continue
           │
           ▼
3. ┌─────────────────────────────────────────┐
   │   AUTHORIZATION (Autorisation = RBAC)   │
   │  "Avez-vous le droit ?"                 │
   │  Vérifie les Roles/RoleBindings         │
   └─────────────────────────────────────────┘
   Si ✗ → Erreur 403 Forbidden
   Si ✓ → Continue
           │
           ▼
4. ┌─────────────────────────────────────────┐
   │  ADMISSION CONTROLLERS (Mutating)       │
   │  "On modifie la requête si besoin"      │
   │  Ex: injecter des labels, des volumes   │
   └─────────────────────────────────────────┘
   Si refusé → Erreur 400 Bad Request
   Si modifié → La requête continue modifiée
           │
           ▼
5. ┌─────────────────────────────────────────┐
   │  VALIDATION (Admission Validating)      │
   │  "Est-ce que c'est correct ?"           │
   │  Vérifie les règles métier              │
   └─────────────────────────────────────────┘
   Si ✗ → Erreur 400 Bad Request
   Si ✓ → Continue
           │
           ▼
6. ┌─────────────────────────────────────────┐
   │  STORAGE (Sauvegarde dans etcd)         │
   │  Écrit dans etcd (avec Raft consensus)  │
   └─────────────────────────────────────────┘
   Si ✗ → Erreur 500 Internal Server Error
   Si ✓ → Retourne 201 Created
           │
           ▼
7. kubectl reçoit la réponse "OK" ✓
   
8. Les contrôleurs voient le changement (via watches)
   └─ ReplicaSet Controller, Scheduler, etc. réagissent
```

### Exemple Pratique : Vous Créez un Pod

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

**Pas 1 : AUTHENTICATION**
```
L'API Server regarde votre certificat TLS / Token
└─ "Tu es bien alice" ✓
```

**Étape 2 : AUTHORIZATION (RBAC)**
```
L'API Server regarde les Roles d'alice
└─ "Tu peux créer des Pods dans 'default'" ✓
└─ (Si tu ne pouvais pas → 403 Forbidden)
```

**Étape 3 : ADMISSION (Mutating)**
```
Des admission controllers peuvent modifier votre Pod :
└─ Injecter un ServiceAccount
└─ Ajouter des labels de sécurité
└─ Injecter des volumes de secret
```

**Étape 4 : ADMISSION (Validating)**
```
Des admission controllers valident :
└─ "L'image est un FQDN valide ?" → Oui
└─ "Les resources requests/limits sont correctes ?" → Oui
└─ "Le Pod ne viole pas les policies de sécurité ?" → Oui
```

**Étape 5 : STORAGE**
```
L'API Server écrit dans etcd
└─ Raft consensus : OK sur la majorité
└─ Retourne 201 Created
```

**Étape 6 : Controllers Réagissent**
```
Scheduler voit : "Nouveau Pod sans nœud assigné"
└─ Assigne le Pod à worker-1

kubelet sur worker-1 voit : "Nouveau Pod pour moi"
└─ Lance le container
```

---

## 5. ⚠️ CRITIQUE : kubeconfig et Connexion au Cluster

### Qu'est-ce que kubeconfig ?

**kubeconfig** = Un fichier YAML qui contient les infos pour se connecter à un cluster Kubernetes.

Normalement : `~/.kube/config`

### Structure d'un kubeconfig

```yaml
apiVersion: v1
kind: Config
clusters:
  - name: my-cluster
    cluster:
      server: https://kube-1.epitech:6443    # Adresse de l'API server
      certificate-authority-data: LS0tLS1CRUdJTi... # Certificat CA
  - name: prod-cluster
    cluster:
      server: https://prod.kube:6443
      certificate-authority-data: ...

contexts:
  - name: my-cluster-admin              # Nom du contexte
    context:
      cluster: my-cluster               # Quel cluster utiliser
      user: admin                       # Quel utilisateur utiliser
      namespace: default                # Namespace par défaut

current-context: my-cluster-admin       # Contexte par défaut

users:
  - name: admin
    user:
      client-certificate-data: LS0tLS... # Votre certificat TLS
      client-key-data: LS0tLS...        # Votre clé TLS privée
  - name: service-account
    user:
      token: eyJhbGciOiJIUzI1NiIs...    # Token JWT (alternative au certificat)
```

### Comment kubectl sait à quel cluster parler

```bash
# kubectl utilise le kubeconfig pour :
# 1. Lire l'adresse de l'API server
# 2. Charger votre certificat/token
# 3. Se connecter avec TLS

kubectl config view                    # Voir votre kubeconfig
kubectl config current-context         # Voir le contexte actuel
kubectl config use-context prod        # Changer de cluster/contexte
```

### Commandes Utiles

```bash
# Lister les clusters dans kubeconfig
kubectl config get-clusters

# Lister les contextes
kubectl config get-contexts

# Voir le contexte courant
kubectl config current-context

# Changer de contexte
kubectl config use-context my-cluster-admin

# Voir toute la configuration
kubectl config view

# Voir le kubeconfig brut
cat ~/.kube/config
```

### ⚠️ Protection du kubeconfig

**JAMAIS** committer kubeconfig dans Git !

```bash
# ❌ FAUX
git add ~/.kube/config
git push

# ✓ VRAI
# Garder kubeconfig en local, bien protégé
chmod 600 ~/.kube/config
```

---

## 6. ⚠️ CRITIQUE : API Versioning dans Kubernetes

### Qu'est-ce qu'apiVersion ?

**apiVersion** = La version de l'API Kubernetes utilisée pour cet objet.

### Différences Entre les Versions

```yaml
# API v1 (ancienne) - Pods, Services, ConfigMaps
apiVersion: v1
kind: Pod

# API apps/v1 (moderne) - Deployments, ReplicaSets, StatefulSets
apiVersion: apps/v1
kind: Deployment

# API batch/v1 - Jobs, CronJobs
apiVersion: batch/v1
kind: Job
```

### Pourquoi les Versions ?

Kubernetes évolue, et les API changent. Les versions garantissent la **compatibilité vers l'avant**.

**Exemple** : D'anciens Deployments écrit avec `extensions/v1beta1` fonctionnent toujours avec Kubernetes 1.30, même si la version actuelle est `apps/v1`.

### Les API Groups Principaux

| API Group | Version | Objets | Notes |
|-----------|---------|--------|-------|
| (vide `""`) | `v1` | Pod, Service, ConfigMap, Secret, Namespace | API coeur, très stable |
| `apps` | `v1` | Deployment, ReplicaSet, StatefulSet, DaemonSet | Objets de haut niveau |
| `batch` | `v1` | Job, CronJob | Tâches planifiées |
| `rbac.authorization.k8s.io` | `v1` | Role, RoleBinding, ClusterRole, ClusterRoleBinding | Sécurité |
| `networking.k8s.io` | `v1` | NetworkPolicy, Ingress | Réseau |
| `storage.k8s.io` | `v1` | StorageClass, VolumeAttachment | Stockage |

### Comment Trouver la Bonne apiVersion ?

```bash
# Lister les API groups disponibles
kubectl api-resources

# Voir les versions pour une ressource spécifique
kubectl api-resources --api-group=apps

# Voir le schéma complet d'une ressource
kubectl explain deployment
kubectl explain deployment.spec
```

### Exemple Complet

```bash
$ kubectl explain deployment
KIND:     Deployment
VERSION:  apps/v1

DESCRIPTION:
    Deployment enables declarative updates for Pods and ReplicaSets.
    
FIELDS:
   apiVersion   <string>
     APIVersion defines the versioned schema of this object.
     
   kind <string>
     Kind is a string value representing the REST resource this object represents.
```

---

## 7. ⚠️ CRITIQUE : Communication Entre Composants (Pas de Parole Directe)

### Fausse Croyance : "Le Scheduler Parle au kubelet"

**❌ FAUX**

Le scheduler ne "parle" pas directement aux kubelets.

### Voici Comment Ça Marche Vraiment

```
┌──────────────┐
│  Scheduler   │
└──────┬───────┘
       │
       │ (1) Lit etcd via watch
       │     "Nouveau Pod sans nœud"
       │
       ▼
┌─────────────────────────────┐
│  etcd (base de données)     │
└──────────┬──────────────────┘
           │
           │ (2) Scheduler écrit dans etcd
           │     "nodeName: worker-1"
           │
           ▼
    ┌──────────────┐
    │  kubelet     │
    │ (worker-1)   │
    └──────┬───────┘
           │
           │ (3) Lit etcd via watch
           │     "Pod assigné à moi"
           │
           └─→ Lance le conteneur
```

### Schéma Correct des Composants

```
         kubectl
           │
           ▼ (HTTPS)
    ┌─────────────────┐
    │   API Server    │ ← Point d'entrée unique
    └────────┬────────┘
             │
    ┌────────┴────────┐
    │                 │
┌───▼──┐          ┌──▼──┐
│ etcd │          │ Pods │ (via kubelet)
└──────┘          └──────┘
    ▲                │
    │ (watch)    (polling)
    │                │
 ┌──┴──┐    ┌─────┬─┴──┐
 │Sched│    │Contr│Kube│
 │uler │    │ller │let │
 └─────┘    └─────┴────┘

Tous lisent/écrivent via l'API Server
Pas de communication directe
```

### Avantage de Cette Architecture

- ✓ **Sécurité** : Tout passe par RBAC et admission controllers
- ✓ **Consistance** : Une seule source de vérité (etcd)
- ✓ **Scalabilité** : Pas besoin de connecter directement tous les composants

---

## 8. Résumé

| Concept | Points Clés |
|---------|-----------|
| **Pipeline API Server** | Auth → RBAC → Admission Mutating → Admission Validating → Storage (etcd) |
| **kubeconfig** | Fichier `~/.kube/config` avec infos du cluster, certificats, tokens |
| **apiVersion** | Version de l'API (v1, apps/v1, batch/v1, etc.) pour compatibilité |
| **Communication** | Les composants NE COMMUNIQUENT PAS directement → tout passe par API + etcd |
| **API Server HA** | Plusieurs replicas de l'API server avec un load balancer devant |
- `"batch"` : Jobs, CronJobs
- `"rbac.authorization.k8s.io"` : Roles, RoleBindings
- `"networking.k8s.io"` : NetworkPolicies
- `"*"` : Tous les API groups

---

## 4. Comment RBAC Fonctionne en Pratique

### Flux d'une Requête kubectl apply

```
1. kubectl apply -f deployment.yaml
   ↓
2. API Server reçoit
   ├─ Authentification : "Je suis alice (via certificat)"
   ├─ Extraire l'utilisateur : "alice"
   └─ RBAC Check
       ├─ Chercher tous les RoleBindings/ClusterRoleBindings pour "alice"
       ├─ Trouver les Roles/ClusterRoles associés
       ├─ Vérifier : "Y a-t-il une rule qui autorise 'create Deployments' ?"
       │   Oui → Continue ✓
       │   Non → Retourne 403 Forbidden ✗
       └─ Appeler les admission controllers
          ├─ (validation, mutation, etc.)
          └─ Si OK, enregistrer dans etcd

3. etcd sauvegarde
```

### Exemple: Alice Crée un Deployment

**Situation :**
- Alice est dans le groupe "developers"
- Developers ont le rôle "deployer"
- Le rôle "deployer" autorise : `create, update, get Deployments`

```
Alice : kubectl apply -f app.yaml (crée un Deployment)
         ↓
API Server :
  1. Authentification : Alice ✓
  2. RBAC : 
     - Cherche les Roles d'Alice
     - Trouve "deployer" via GroupBinding
     - Vérifie : "create Deployments" ✓ OK
  3. Crée le Deployment
```

### Exemple: Alice Accède à un Secret

**Situation :**
- Alice a le rôle "deployer" (create/update/get Deployments)
- Mais le rôle ne mentionne pas "secrets"

```
Alice : kubectl get secret my-secret
         ↓
API Server :
  1. Authentification : Alice ✓
  2. RBAC :
     - Cherche les Roles d'Alice
     - Trouve "deployer"
     - Vérifie : "get secrets" ✗ NOT FOUND
  3. Retourne : 403 Forbidden
```

---

## 5. ServiceAccounts et RBAC

### Qu'est-ce qu'un ServiceAccount ?

Un **ServiceAccount** est une "identité" pour les Pods.

Quand vous créez un Pod, vous spécifiez quel ServiceAccount il utilise :

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: my-app
spec:
  serviceAccountName: my-app-sa
  containers:
  - name: app
    image: my-app:1.0
```

### Comment le Pod s'Authentifie

Quand le Pod tourne et appelle l'API Server :

```
Pod dans le container :
  curl -k -H "Authorization: Bearer $(cat /run/secrets/kubernetes.io/serviceaccount/token)" \
       https://kubernetes.default.svc.cluster.local/api/v1/pods

API Server reçoit :
  Token = un JWT signé contenant : "Pod = my-app-sa dans namespace default"
  ↓
Authentification : ServiceAccount "my-app-sa" ✓
  ↓
RBAC : Vérifie les RoleBindings du ServiceAccount
```

### Exemple: Pod qui Liste les Pods

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  namespace: default
  name: my-app-sa
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  namespace: default
  name: pod-lister
rules:
- apiGroups: [""]
  resources: ["pods"]
  verbs: ["list", "get"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  namespace: default
  name: my-app-read-pods
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: pod-lister
subjects:
- kind: ServiceAccount
  name: my-app-sa
```

Résultat : Le Pod `my-app` peut lister et lire les Pods du namespace.

---

## 6. Admission Controllers : Qu'est-ce que c'est ?

### Définition

Les **Admission Controllers** sont des composants de l'API Server qui **valident, mutent, ou refusent** les requêtes **après authentification et RBAC**.

```
Requête kubectl apply
   ↓
Authentification ✓
   ↓
RBAC ✓
   ↓
Admission Controllers ← Vous êtes ici
   ├─ Validating Admission Controllers (refusent)
   └─ Mutating Admission Controllers (modifient)
   ↓
Enregistrement dans etcd ✓
```

### Validating vs Mutating

**Validating** : Vérifie que la requête est valide, sinon refuse.
- Exemple : "Je ne permets que les images Docker signées"
- Refuses la requête → 400 Bad Request

**Mutating** : Modifie la requête avant l'enregistrement.
- Exemple : "Ajoute des labels par défaut"
- Accepte mais **change** la requête

### Admission Controllers Natifs

Kubernetes est livré avec des dizaines d'admission controllers intégrés.

#### Validating Samples

| Controller | Rôle |
|-----------|------|
| `NamespaceLifecycle` | Empêche de créer des Pods dans un namespace terminé |
| `ImagePolicyWebhook` | Valide les images (custom) |
| `PodSecurityPolicy` | Valide la sécurité des Pods |
| `NetworkPolicyValidator` | Valide les NetworkPolicies |

#### Mutating Samples

| Controller | Rôle |
|-----------|------|
| `DefaultStorageClass` | Ajoute une StorageClass par défaut |
| `ServiceAccountTokenAdmitter` | Ajoute les tokens ServiceAccount |
| `PodPreset` | Injecte des variables et volumes |

---

## 7. Pouvez-vous Contrôler les Admission Controllers ?

### Oui, Mais Avec Prudence

#### Comment Activer/Désactiver

Les admission controllers qui sont activés par défaut :

```
kubelet --enable-admission-plugins=NamespaceLifecycle,LimitRanger,ServiceAccount
```

Ou avec un fichier de config.

**Mais** : C'est une configuration au démarrage de l'API Server, pas quelque chose que vous modifiez dynamiquement.

#### Webhooks Personnalisés (ValidatingAdmissionWebhook / MutatingAdmissionWebhook)

Vous **pouvez** créer vos propres admission controllers via webhooks :

```yaml
apiVersion: admissionregistration.k8s.io/v1
kind: ValidatingWebhookConfiguration
metadata:
  name: my-validator
webhooks:
- name: my-validator.example.com
  clientConfig:
    service:
      name: validator-service
      namespace: default
      path: "/validate"
    caBundle: <base64 CA cert>
  rules:
  - operations: ["CREATE"]
    apiGroups: [""]
    apiVersions: ["v1"]
    resources: ["pods"]
```

Traduction :
- "Avant de créer un Pod, appelle mon webhook (un serveur HTTP)"
- "Mon serveur dit OK ou pas"
- "Si pas OK, refuse le Pod"

### Contrôle Access Control

Vous ne pouvez **pas** modifier les admission controllers natifs sans redémarrer l'API Server.

**Mais vous pouvez :**
1. Écrire un webhook personnalisé (ValidatingAdmissionWebhook)
2. Déployer un serveur qui vérifie vos règles
3. Enregistrer le webhook auprès de Kubernetes
4. Kubernetes appellera votre serveur avant chaque requête

---

## 8. RBAC en Détail : Roles vs RoleBindings vs ClusterRoles

*(Répond complètement à la question "Quelles sont les différences")*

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
- kind: Group
  name: developers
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

**Permissions d'Alice** :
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

## 9. Où Sont Stockés les RoleBindings et ClusterRoleBindings ?

### Réponse Courte

**Dans etcd**, comme tous les objets Kubernetes.

### Chemin dans etcd

```
/kubernetes.io/rolebindings/default/my-rolebinding
/kubernetes.io/clusterrolebindings/my-clusterrolebinding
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

---

## 10. Webhooks (Validating & Mutating)

### Qu'est-ce que c'est ?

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

### Cas d'Usage Courants

- **Injection de sidecars** (proxy réseau, logging)
- **Validation personnalisée** (security policies)
- **Mutation automatique** (labels, annotations)
- **Intégration avec des systèmes externes** (secrets, config)

---

## 11. Résumé RBAC & Admission

### RBAC : 4 Concepts
- **Role/ClusterRole** : Ensemble de permissions
- **RoleBinding/ClusterRoleBinding** : Attache un rôle à un utilisateur/groupe/SA
- **ServiceAccount** : Identité pour les Pods
- **Verbes** : Actions (create, get, list, delete, etc.)
- **Où stockés** : Dans etcd comme tous les objets K8s

### Admission Controllers : 2 Types
- **Validating** : Refuse les requêtes invalides
- **Mutating** : Modifie les requêtes valides
- **Webhooks** : Vous pouvez créer les vôtres via ValidatingWebhookConfiguration/MutatingWebhookConfiguration

### Flux Complet
```
Requête → Authentification → RBAC → Validating Webhooks → 
Mutating Webhooks → Built-in Mutating → etcd
```

### Ce que Vous Pouvez Contrôler
- ✓ Créer des Roles/RoleBindings
- ✓ Créer des ServiceAccounts et les configurer avec RBAC
- ✓ Créer des ValidatingAdmissionWebhooks personnalisés
- ✓ Créer des MutatingAdmissionWebhooks personnalisés
- ✗ Modifier les admission controllers intégrés (redémarrage API Server nécessaire)
