# GitOps : les composants de plateforme, pilotés par ArgoCD

Ce dossier est la **source de vérité** de l'état voulu des composants de plateforme
(Traefik, cert-manager, Headlamp, ArgoCD lui-même...) : plus de `helm upgrade --install`
manuel pour eux après le bootstrap (voir `infra/ansible/roles/argocd/`) — seul un commit Git
ici déclenche un changement, appliqué automatiquement par ArgoCD (réconciliation).

Décision #4 du cadrage (un seul repo, deux dossiers) : ce dossier (`infra/`) contient
l'infrastructure, `app/` (à venir, jalon J6) contiendra l'application.

## Organisation (Kustomize imposé par le sujet)

```
infra/gitops/
├── base/                  un dossier par composant, la configuration "nue"
│   ├── traefik/
│   ├── cert-manager/
│   └── headlamp/
└── overlays/
    └── production/        référence tous les base/, + patches propres à cet environnement
        └── kustomization.yaml
```

- **`base/<composant>/`** : pas de duplication, pas de templating (contrairement à Helm) —
  Kustomize décline une configuration de base en overlays. Chaque composant garde son chart
  Helm officiel (même versions que celles utilisées par Ansible jusqu'ici), inflaté par
  Kustomize lui-même via le champ `helmCharts` de `kustomization.yaml` (`kustomize build
  --enable-helm`) : on respecte l'obligation Kustomize du sujet **sans** réécrire chaque
  manifeste Kubernetes à la main.
- **`overlays/production/`** : le seul overlay pour l'instant (une seule "production" à
  trois nœuds) ; la structure reste prête pour un `overlays/staging/` si besoin un jour.
- **Un seul repo** : les `Application` ArgoCD de `infra/gitops/apps/` (à venir, VIR-56)
  pointeront vers ce même repo, juste un chemin différent — pas de dépôt séparé pour l'infra.

## Pourquoi vide pour l'instant

VIR-52 pose la structure ; VIR-56 la remplit (migration de Traefik, cert-manager et Headlamp
depuis leur installation Ansible actuelle vers ce dossier, puis déclaration des `Application`
ArgoCD correspondantes). Les rôles Ansible (`roles/traefik`, `roles/cert_manager`,
`roles/headlamp`) restent la référence tant que VIR-56 n'est pas fait.
