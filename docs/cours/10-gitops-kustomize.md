# 10 — GitOps : Kustomize + ArgoCD/FluxCD ⚠ Kustomize imposé

## Pourquoi ce chapitre

C'est le cœur méthodologique du projet : "a GitOps repository holding all these reusable component manifests (kustomize), reconciled by a GitOps operator (ArgoCD or FluxCD, justified choice)". Kustomize est imposé pour l'organisation des manifestes ; le choix de l'opérateur (ArgoCD/FluxCD) est à justifier. C'est aussi ce qui est démontré en live : "deploying a new version of the application through your GitOps operator... not a manual first-time setup".

## Le principe GitOps

GitOps applique le principe de réconciliation de Kubernetes (chapitre 01) à un niveau supérieur : **Git devient la source de vérité de l'état désiré** de tout le cluster (composants d'infra + applications). Un opérateur tournant dans le cluster observe en continu un ou plusieurs repos Git et **applique automatiquement** tout écart entre l'état désiré (Git) et l'état réel (cluster) — c'est la **réconciliation**.

Conséquences directes :

- plus de `kubectl apply` manuel en fonctionnement normal — seul un commit Git déclenche un changement ;
- une **dérive manuelle** (quelqu'un modifie le cluster à la main) est détectée et peut être corrigée automatiquement (auto-heal) ;
- l'historique Git = l'historique des déploiements (audit, rollback par `git revert`).

## Kustomize : organiser les manifestes sans templating

Kustomize permet de définir une configuration **base** puis de la décliner en **overlays** (environnements, variantes) sans dupliquer le YAML ni utiliser de templating (contrairement à Helm, chapitre 11) :

```text
infrastructure/
├── base/
│   ├── monitoring/
│   │   ├── kustomization.yaml
│   │   └── ...
│   ├── logging/
│   ├── ingress/
│   └── gitops-operator/
└── overlays/
    └── production/
        ├── kustomization.yaml     # référence base/ + patches spécifiques
        └── patches/
```

```yaml
# base/monitoring/kustomization.yaml
resources:
  - namespace.yaml
  - helmrelease.yaml   # ou manifestes bruts
```

```yaml
# overlays/production/kustomization.yaml
resources:
  - ../../base/monitoring
  - ../../base/logging
patches:
  - path: patches/monitoring-resources.yaml
    target:
      kind: Deployment
      name: prometheus
```

Kustomize gère aussi nativement les `configMapGenerator`/`secretGenerator`, les `namePrefix`/`nameSuffix`, et l'ajout de labels/annotations en masse — utile pour respecter les labels standards imposés (chapitre 01).

## Choisir l'opérateur GitOps

### ArgoCD

- UI web riche (visualisation de l'arbre de ressources, statuts sync/health en un coup d'œil).
- Modèle "pull" : une `Application` CRD référence un repo Git + un chemin (peut être un dossier Kustomize) + une destination cluster/namespace.
- Concepts clés : **Sync** (le contenu Git a-t-il été appliqué ?) et **Health** (les ressources appliquées sont-elles saines — pods Running, Deployment disponible...) — exactement les deux statuts que le sujet demande de vérifier ("automate the deployment and verify the application status through your GitOps operator (sync and health)").
- `ApplicationSet` permet de générer plusieurs `Application` (ex. une par overlay) automatiquement.

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: myapp
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://github.com/<org>/kube-application
    targetRevision: main
    path: overlays/production
  destination:
    server: https://kubernetes.default.svc
    namespace: myapp
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
```

### FluxCD

- Plus "natif Kubernetes" : tout se pilote par CRDs (`GitRepository`, `Kustomization`), pas d'UI propre par défaut (mais un plugin CLI `flux` puissant, et une UI communautaire type Weave GitOps/Headlamp plugin).
- Modèle également "pull", très modulaire (composants indépendants : source-controller, kustomize-controller, helm-controller, notification-controller...).
- Intègre nativement Kustomize dans son modèle (`Kustomization` CRD = wrapper direct autour de `kustomize build`).

```yaml
apiVersion: source.toolkit.fluxcd.io/v1
kind: GitRepository
metadata:
  name: myapp
spec:
  interval: 1m
  url: https://github.com/<org>/kube-application
  ref:
    branch: main
---
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: myapp
spec:
  interval: 5m
  path: ./overlays/production
  prune: true
  sourceRef:
    kind: GitRepository
    name: myapp
  healthChecks:
    - apiVersion: apps/v1
      kind: Deployment
      name: myapp
      namespace: myapp
```

### Comment choisir

| Critère | ArgoCD | FluxCD |
| --- | --- | --- |
| UI intégrée | Oui, très visuelle | Non (CLI + dashboards tiers) |
| Intégration Kustomize | Bonne | Native, quasi 1:1 |
| Multi-repo (infra + app séparés) | Plusieurs `Application` | Plusieurs `GitRepository`/`Kustomization` |
| Sync/health visibles facilement | Très facile (UI) | Nécessite `flux get` ou une UI tierce |
| Courbe d'apprentissage | Rapide grâce à l'UI | Un peu plus abstraite (CRDs seulement) |

Pour une démo live où le jury doit **voir** "sync" et "health" en direct, ArgoCD a un avantage pratique évident (UI). FluxCD reste un choix tout à fait justifiable si l'équipe préfère une approche 100% CLI/CRD et plus légère en ressources.

## Deux dépôts, deux opérateurs de flux (ou un seul opérateur, deux Applications)

Le sujet impose la séparation infra/application (deux repos ou deux répertoires — cadrage §11). Concrètement avec ArgoCD : deux `Application` distinctes (une pointant vers `infrastructure/overlays/production`, une vers `application/overlays/production`). Avec FluxCD : deux couples `GitRepository`/`Kustomization`.

## Le "bootstrap" : l'œuf et la poule

L'opérateur GitOps lui-même doit être installé quelque part — généralement une installation initiale manuelle (Helm/manifeste) faite par Ansible ou un script one-shot, **puis** l'opérateur se gère lui-même en GitOps (pattern "app of apps" pour ArgoCD, ou une `Kustomization` qui se référence elle-même pour Flux). Documente clairement cette étape de bootstrap — c'est la seule étape "manuelle" légitime.

## À retenir pour la soutenance

Démo vivante : faire un commit Git changeant une version d'image ou une config, montrer l'opérateur détecter la dérive, resynchroniser, et passer `Healthy`/`Synced` — sans aucune commande `kubectl apply` manuelle pendant la démo.
