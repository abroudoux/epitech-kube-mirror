# 07 — Dashboard d'administration

## Pourquoi ce chapitre

Le sujet demande un dashboard "user-friendly" pour accéder et gérer les conteneurs, et impose qu'il soit couvert par l'authentification OIDC (chapitre 15).

## Deux options suggérées

### Kubernetes Dashboard (officiel)

- Projet officiel de la communauté Kubernetes.
- Vue d'ensemble des ressources (pods, deployments, services, logs, exec dans un conteneur, métriques si `metrics-server` est installé).
- Authentification native : token de ServiceAccount ou kubeconfig. L'intégration OIDC se fait en le plaçant derrière un reverse proxy qui gère l'auth (ex. `oauth2-proxy` devant l'Ingress, relié à Dex), car le Dashboard ne parle pas nativement OIDC.
- Plus "lourd" visuellement, interface un peu datée mais très complète.

### Headlamp

- Alternative plus moderne (Microsoft/CNCF sandbox), UI plus rapide, plugins extensibles.
- Supporte **l'authentification OIDC directement en natif** dans certaines versions/déploiements (via un plugin d'auth), ce qui simplifie potentiellement l'intégration avec Dex par rapport au Dashboard classique.
- Communauté plus jeune, un peu moins de documentation que le Dashboard officiel.

## Comment choisir

| Critère | kubernetes-dashboard | Headlamp |
| --- | --- | --- |
| Maturité | Très élevée | Récente mais stable |
| Intégration OIDC | Indirecte (proxy devant) | Peut être plus directe selon la version |
| Richesse fonctionnelle | Très complète | Complète, orientée simplicité |
| Charge pour ce projet | Faible (bien documenté) | Faible à moyenne |

Argument de choix typique : "Headlamp pour une intégration OIDC plus simple et une UI plus légère" ou "kubernetes-dashboard car officiel et très documenté, avec `oauth2-proxy` en frontal pour l'OIDC".

## Déploiement (exemple kubernetes-dashboard, via Helm)

```bash
helm repo add kubernetes-dashboard https://kubernetes.github.io/dashboard/
helm install dashboard kubernetes-dashboard/kubernetes-dashboard \
  --namespace kube-dashboard --create-namespace
```

Expose ensuite via ton Ingress/Gateway (chapitre 03), en HTTPS (chapitre 04), avec accès contraint par OIDC (chapitre 15) — jamais un accès anonyme ou par simple token statique en clair sur une URL publique.

## RBAC associé (voir aussi chapitre 17)

Le dashboard n'a par défaut **aucun droit** dans le cluster : il faut lui associer une `ServiceAccount` avec un `ClusterRoleBinding` adapté (idéalement pas `cluster-admin` en dur pour un bonus RBAC fin — chapitre 17). En couplant avec OIDC, les droits affichés dans l'UI peuvent refléter les vrais droits RBAC de l'utilisateur connecté (mapping groupes OIDC → `RoleBinding`).

## À retenir pour la soutenance

Montre une connexion au dashboard **via OIDC** (pas de token bricolé), et explique quels droits l'utilisateur connecté possède réellement (lien direct avec le chapitre RBAC/OIDC).
