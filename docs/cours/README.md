# Cours Kubernetes — Projet Kube

Ce dossier est un support de révision personnel, construit à partir du sujet `kube-project.pdf`. Chaque fichier couvre un bloc de compétences exigé par le projet : le concept, pourquoi le sujet l'impose, comment ça s'articule avec le reste de la stack, et les commandes/manifestes clés à connaître.

Ordre de lecture conseillé (il suit la dépendance logique entre les briques, pas l'ordre du sujet) :

| # | Fichier | Sujet |
| --- | --- | --- |
| 01 | [kubernetes-fondamentaux.md](01-kubernetes-fondamentaux.md) | Architecture K8s, objets de base, réseau, probes |
| 02 | [ansible-provisioning.md](02-ansible-provisioning.md) | Provisionner le cluster avec Ansible (kubeadm) |
| 03 | [ingress-gateway-api.md](03-ingress-gateway-api.md) | Exposition : Ingress (Nginx/Traefik) vs Gateway API |
| 04 | [https-cert-manager.md](04-https-cert-manager.md) | TLS avec cert-manager + Let's Encrypt |
| 05 | [secrets-configmaps.md](05-secrets-configmaps.md) | Secrets, ConfigMaps, Sealed Secrets / External Secrets |
| 06 | [storage-efs.md](06-storage-efs.md) | Stockage persistant sur EFS (PV/PVC/StorageClass) |
| 07 | [dashboard.md](07-dashboard.md) | Dashboard d'administration (kubernetes-dashboard / Headlamp) |
| 08 | [monitoring.md](08-monitoring.md) | Monitoring : kube-prometheus-stack / VictoriaMetrics |
| 09 | [logging.md](09-logging.md) | Logging avec Loki (+ Promtail/Alloy) |
| 10 | [gitops-kustomize.md](10-gitops-kustomize.md) | GitOps : Kustomize + ArgoCD/FluxCD |
| 11 | [helm.md](11-helm.md) | Helm : conversion docker-compose → chart |
| 12 | [cronjob.md](12-cronjob.md) | CronJob Kubernetes |
| 13 | [registre-prive.md](13-registre-prive.md) | Registre d'images privé et authentifié |
| 14 | [admission-policy.md](14-admission-policy.md) | ValidatingAdmissionPolicy (CEL) |
| 15 | [oidc-dex-keycloak.md](15-oidc-dex-keycloak.md) | Authentification OIDC via Dex + Keycloak |
| 16 | [haute-disponibilite-rollout.md](16-haute-disponibilite-rollout.md) | Réplicas, affinité, rollout progressif |
| 17 | [bonus-securite.md](17-bonus-securite.md) | Bonus : RBAC, kube-rbac-proxy, NetworkPolicy, sécurité Helm |

## Comment utiliser ce cours

- Chaque fichier est autonome : tu peux le lire indépendamment des autres.
- Les commandes sont données à titre d'illustration ; adapte-les aux choix d'outils retenus par l'équipe (cf. `docs/cadrage/cadrage.md`, section 5 — décisions techniques).
- Les points marqués **⚠ imposé par le sujet** ne sont pas négociables ; les alternatives citées ailleurs sont des suggestions à justifier en soutenance.
- Objectif final : être capable, pour chaque brique, d'expliquer *son rôle*, *ses dépendances* et *sa preuve de fonctionnement* — c'est exactement ce qui est évalué en soutenance (cadrage §14).
