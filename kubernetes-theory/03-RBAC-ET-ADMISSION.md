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
