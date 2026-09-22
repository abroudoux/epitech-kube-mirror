# 13 — Registre privé authentifié ⚠ imposé

## Pourquoi ce chapitre

"Publish your application image to a private authenticated registry, and pull images from it" est une exigence imposée du sujet — pas d'image publique Docker Hub pour l'application.

## Options de registre privé

| Option | Description |
| --- | --- |
| **Amazon ECR (Elastic Container Registry)** | Registre géré AWS, cohérent avec l'infra existante, authentification via IAM |
| **Harbor** | Registre open source auto-hébergé dans le cluster, riche (scan de vulnérabilités, RBAC projets, webhooks) |
| **Registre Docker basique + htpasswd** | Le plus simple : conteneur `registry:2` + authentification basique, à déployer soi-même dans le cluster |
| **GitHub Container Registry (ghcr.io)** | Registre géré, lié à un compte/organisation GitHub, authentification par token |

Le sujet ne l'impose pas nommément — à choisir et justifier. Vu que l'infra est déjà sur AWS avec accès IAM disponible, **ECR** est souvent le choix le plus simple à opérer (pas d'auto-hébergement, IAM déjà en place). **Harbor** est un bon choix si l'équipe veut démontrer une maîtrise plus poussée (scan de vulnérabilités, lien avec le bonus "évaluation de la sécurité des artefacts Helm", chapitre 17).

## Publier une image

```bash
docker build -t <registre>/<projet>/myapp:1.0.0 .
docker login <registre>                       # auth avant push
docker push <registre>/<projet>/myapp:1.0.0
```

Avec ECR :

```bash
aws ecr get-login-password --region <region> | \
  docker login --username AWS --password-stdin <account-id>.dkr.ecr.<region>.amazonaws.com
```

## Faire tirer l'image par Kubernetes : `imagePullSecrets`

Kubernetes a besoin d'un `Secret` de type `kubernetes.io/dockerconfigjson` pour s'authentifier au registre lors du `docker pull` fait par le kubelet/containerd :

```bash
kubectl create secret docker-registry regcred \
  --docker-server=<registre> \
  --docker-username=<user> \
  --docker-password=<password-ou-token> \
  --docker-email=<email> \
  -n myapp
```

```yaml
spec:
  imagePullSecrets:
    - name: regcred
  containers:
    - name: myapp
      image: <registre>/<projet>/myapp:1.0.0
```

Ce secret suit les mêmes règles que les autres (chapitre 05) : jamais en clair dans Git — chiffré via Sealed Secrets/External Secrets comme les autres.

## Avec ECR + IAM : éviter un secret statique

Si tes nœuds ont un rôle IAM (instance profile) avec les droits `ecr:GetAuthorizationToken`/`ecr:BatchGetImage`, containerd peut s'authentifier automatiquement à ECR sans `imagePullSecrets` statique (credential helper). C'est plus propre (pas de token à faire tourner/rotate manuellement) mais demande une configuration IAM en amont — à évaluer selon l'accès dont dispose ton équipe sur le compte AWS du lab.

## Chart Helm et registre privé

Dans le chart de l'application (chapitre 11), le registre et les pull secrets doivent être paramétrables via `values.yaml` :

```yaml
image:
  repository: <registre>/<projet>/myapp
  tag: "1.0.0"
  pullPolicy: IfNotPresent
imagePullSecrets:
  - name: regcred
```

## Points de vigilance

- Vérifie que **tous les nœuds** (kube-1, kube-2, kube-3) peuvent effectivement joindre le registre choisi (réseau, DNS, éventuel firewall AWS).
- `pullPolicy: Always` force un contrôle d'authentification à chaque déploiement (utile en démo pour prouver que l'auth fonctionne réellement), mais consomme plus de bande passante — `IfNotPresent` est le choix par défaut raisonnable.
- C'est aussi un bon candidat pour la ValidatingAdmissionPolicy (chapitre 14) : "enforcing... an allowed image registry" — refuser toute image qui ne vient pas du registre privé autorisé.

## À retenir pour la soutenance

Montre le push de l'image vers le registre privé, le pull effectif par le cluster (avec `imagePullSecrets`), et explique ce qui empêcherait un pod d'utiliser une image publique non autorisée (lien avec la politique d'admission).
