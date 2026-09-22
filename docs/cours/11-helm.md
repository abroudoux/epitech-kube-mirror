# 11 — Helm : convertir l'application docker-compose ⚠ imposé

## Pourquoi ce chapitre

Le sujet impose de convertir une application fournie en `docker-compose.yml` (disponible sur MyEpitech) en un **Helm chart maison**, et d'utiliser le **chart officiel** pour sa base de données. C'est le second grand jalon du projet, après le socle infra (cadrage J6).

## Helm en une phrase

Helm est le "gestionnaire de paquets" de Kubernetes : un **chart** est un ensemble de manifestes templatés (Go templates) + des valeurs par défaut (`values.yaml`), packagés et versionnés, installables/désinstallables/upgradables comme une unité (une **release**).

## Différence avec Kustomize

| | Helm | Kustomize |
| --- | --- | --- |
| Mécanisme | Templating (Go templates) + valeurs | Patches déclaratifs sur du YAML brut |
| Packaging/versionning | Oui (chart versionné, releases) | Non (juste des overlays de fichiers) |
| Cas d'usage typique | Distribuer une appli/un composant réutilisable | Personnaliser des manifestes existants par environnement |
| Utilisation ici | Chart de l'application + chart officiel DB | Organisation des repos GitOps (infra et app) |

Les deux sont complémentaires dans ce projet : Helm produit les manifestes de l'app, Kustomize (ou FluxCD `HelmRelease`/ArgoCD source Helm) les intègre dans le flux GitOps.

## Étapes de conversion docker-compose → Helm chart

1. **Analyser le `docker-compose.yml`** : services, images, ports, variables d'environnement, volumes, dépendances entre services (`depends_on`), réseaux.
2. **Mapper chaque service** vers des objets Kubernetes :
   - un service applicatif (backend, frontend) → `Deployment` + `Service` (+ `Ingress` si exposé publiquement) ;
   - une base de données → chart officiel (voir plus bas), pas réécrit à la main ;
   - les volumes `docker-compose` → `PersistentVolumeClaim` (chapitre 06 pour la DB) ;
   - les variables d'environnement sensibles → `Secret` (chapitre 05), le reste → `ConfigMap`.
3. **Structurer le chart** :

```text
chart/
├── Chart.yaml
├── values.yaml
├── templates/
│   ├── deployment.yaml
│   ├── service.yaml
│   ├── ingress.yaml
│   ├── configmap.yaml
│   ├── hpa.yaml            # si autoscaling
│   ├── serviceaccount.yaml
│   └── _helpers.tpl        # labels communs, noms générés
└── charts/                 # sous-charts si besoin (rarement pour ce cas)
```

4. **Déclarer la dépendance à la base de données comme sous-chart officiel**, dans `Chart.yaml` :

```yaml
apiVersion: v2
name: myapp
version: 0.1.0
dependencies:
  - name: postgresql
    version: "15.x.x"
    repository: "oci://registry-1.docker.io/bitnamicharts"
    condition: postgresql.enabled
```

```bash
helm dependency update
```

Les charts officiels **Bitnami** (PostgreSQL, MySQL, Redis, MongoDB...) sont le choix standard — bien maintenus, configurables (replication, persistence, resources, métriques), et couvrent directement les exigences du sujet (persistance EFS via `values`, resources requests/limits, etc.).

## `_helpers.tpl` : labels standards factorisés

```gotemplate
{{- define "myapp.labels" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}
```

Réutilisé partout via `{{ include "myapp.labels" . }}` — assure la cohérence des labels imposés (chapitre 01) sur toutes les ressources générées.

## Values : le contrat de configuration

```yaml
image:
  repository: registry.example.com/myapp
  tag: "1.0.0"
replicaCount: 2
resources:
  requests: { cpu: 100m, memory: 128Mi }
  limits: { cpu: 500m, memory: 256Mi }
affinity:
  podAntiAffinity: {}   # cf. chapitre 01
postgresql:
  enabled: true
  auth:
    existingSecret: myapp-db-credentials   # jamais de mot de passe en clair ici
  primary:
    persistence:
      storageClass: efs-sc
```

## Cycle de vie et commandes

```bash
helm lint ./chart
helm template myapp ./chart -f values-production.yaml   # vérifie le rendu sans appliquer
helm install myapp ./chart -f values-production.yaml -n myapp --create-namespace
helm upgrade myapp ./chart -f values-production.yaml -n myapp
helm rollback myapp <revision>
helm history myapp -n myapp
```

En GitOps, tu ne lances pas ces commandes toi-même en fonctionnement normal : c'est l'opérateur (ArgoCD source de type Helm, ou FluxCD `HelmRelease`) qui les exécute à ta place à partir du contenu du repo Git.

## Points de vigilance

- Ne réinvente pas la roue pour la base de données : le sujet demande explicitement le **chart officiel**, pas un chart maison pour la DB.
- Vérifie que le chart officiel choisi expose bien les options nécessaires : persistence sur `storageClassName` custom (EFS), `existingSecret` pour les identifiants (pas de mot de passe généré en clair dans `values.yaml`).
- Le chart maison de l'application doit intégrer *toutes* les best practices du chapitre 01 (labels, resources, probes, anti-affinité) — c'est là que la majorité des points "best practices" du sujet se jouent concrètement.

## À retenir pour la soutenance

Explique le mapping docker-compose → objets Kubernetes service par service, montre `helm template` pour prouver que le chart est valide et cohérent, et justifie le choix du chart officiel de base de données retenu.
