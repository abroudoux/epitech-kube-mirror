# 03 — La documentation existante, expliquée

Ce document explique chaque document de `docs/` : ce qu'il contient, ce qu'il faut en retenir, et où il est incohérent avec les autres. Le PDF du sujet n'ayant pas pu être lu, **les exigences du sujet décrites ici viennent des documents de l'équipe qui le résument** (cadrage et cours) ; il faudra les recouper avec le PDF.

---

## 1. `docs/cadrage/cadrage.md` — le document de référence de l'équipe

### Ce qu'il fixe

**Objectif (§2)** : concevoir et déployer une plateforme Kubernetes sur 3 instances AWS, y convertir une application Docker Compose, et démontrer : cluster reproductible (Ansible), séparation infra/app, GitOps, HTTPS partout, OIDC commun (outils + API Kubernetes), métriques et logs, secrets sécurisés, base de données persistante sur EFS, haute disponibilité, politique d'admission native, déploiement progressif où une version défaillante ne reçoit pas de trafic.

**Contraintes imposées (§3)** — c'est la liste à connaître par cœur :
1. 3 nœuds `kube-1`, `kube-2`, `kube-3` ; `kube-1` = control plane + worker ; `kube-2`/`kube-3` = workers.
2. Accès initial par AWS SSM Session Manager.
3. Provisionnement reproductible avec Ansible.
4. Exposition par Ingress ou Gateway API accessible par **NodePort**.
5. DNS public `sslip.io` ou `nip.io` à partir de l'IP publique stable de `kube-1`.
6. HTTPS avec cert-manager + Let's Encrypt.
7. Authentification OIDC **via Dex**, fédérée avec un fournisseur d'identité déployé dans le cluster ; couvre l'API Kubernetes, `kubectl` et tous les outils.
8. Politique d'admission **native** : `ValidatingAdmissionPolicy` + CEL.
9. Registre privé authentifié.
10. Base de données persistante sur l'EFS du groupe.
11. GitOps avec Kustomize ; Helm chart maison pour l'application + chart officiel pour la base.
12. Séparation infrastructure / application (deux dépôts ou deux répertoires).
13. Documentation des procédures et des choix.
14. Les machines sont **arrêtées chaque soir** : la solution doit survivre au redémarrage sans dépendre des IP publiques variables des workers.

**Rôles (§6)** : PIL (pilotage), INF (infrastructure), SEC (sécurité/identité), OPS (GitOps/observabilité), APP (application). **RACI (§7-8)** : R réalise, A valide (un seul par livrable), C consulté, I informé. Aucun nom n'est encore attribué (« À attribuer »).

**Jalons (§9)** J0 à J9 :

| Jalon | Contenu | Responsable |
| --- | --- | --- |
| J0 | Cadrage validé | PIL |
| **J1** | **Cluster reproductible** (Ansible, 3 nœuds Ready) — *notre travail actuel* | INF |
| J2 | Exposition HTTPS (Ingress, NodePort, DNS, cert-manager) | SEC |
| J3 | GitOps infrastructure | OPS |
| J4 | Sécurité et identité (OIDC, secrets, admission, RBAC) | SEC |
| J5 | Observabilité (métriques, alertes, logs, dashboard) | OPS |
| J6 | Application convertie (image, Helm, probes, replicas) | APP |
| J7 | Persistance (EFS) et CronJob | INF |
| J8 | GitOps application et rollout | APP |
| J9 | Livraison et soutenance | PIL |

**Critères de passage du J1 (§10)** — ce que le code doit satisfaire :
- les trois nœuds sont `Ready` ;
- l'installation est faite par Ansible ;
- **un autre membre peut rejouer la procédure** ;
- **aucun lien interne ne dépend de l'adresse publique variable d'un worker**.

**Dépôts (§11)** : structure indicative `ansible/`, `infrastructure/`, `application/`, `docs/` avec sous-dossiers (`inventories/playbooks/roles`, `base/components/overlays`, `chart/base/overlays`, `architecture/cadrage/decisions/procedures/preuves`). Notre arborescence suit cette structure (`ansible/`, `docs/decisions/`, `docs/procedures/`).

**Définition de terminé (§12)** : intégré, relu par un autre membre, reproductible depuis la doc, déployé sans étape manuelle cachée, testé, avec preuve pour la soutenance, intégré aux autres composants, sans secret en clair.

**Scénario de démo (§14)** en 12 points, dont le n°2 : « la création ou la reconstruction du cluster avec Ansible » — c'est exactement ce que `site.yml` + `destroy.yml` doivent permettre en direct.

**Risques (§15)** liés à notre travail : *cluster non reproductible*, *dépendance aux IP publiques des workers*, *EFS mal intégré*, *OIDC traité trop tard*.

**Checklist ouverte (§17)** : noms, attribution des périmètres, RACI nominatif, dates, confirmer les accès AWS SSM et les adresses privées *(fait en partie pendant cette session)*, récupérer l'application sur MyEpitech, choisir les outils, **définir les conventions de branches, revues et validation** *(non fait)*, etc.

**Tableau des décisions (§5)** : tous « À décider » dans le cadrage, mais les choix ont été faits ailleurs (voir ci-dessous).

---

## 2. `docs/TECH_CHOICES_SUMMARY.md` — les 6 choix (2026-10-02)

| # | Composant | Choix |
| --- | --- | --- |
| 1 | Ingress | **Traefik** |
| 2 | Fournisseur d'identité | **Keycloak** |
| 3 | Secrets | **External Secrets** (AWS Secrets Manager possible) |
| 4 | Monitoring | **kube-prometheus** |
| 5 | Dashboard | **Headlamp** |
| 6 | GitOps | **ArgoCD** |

Contient aussi le budget de ressources (≈ 2,65 CPU / 4,5 Gio pour l'infra, ≈ 0,85 CPU / 1,3 Gio pour l'app), un planning (octobre-novembre J1-J3, décembre J4-J5, janvier J6, début février rendu) et les prochaines étapes (créer la structure, commencer l'Ansible).

## 3. `docs/ARCHITECTURE.md` — l'architecture cible (680 lignes de schémas)

Sections : vue d'ensemble du cluster ; couche 1 Ingress et HTTPS ; couche 2 authentification et sécurité (Keycloak, ValidatingAdmissionPolicy, External Secrets) ; couche 3 monitoring (kube-prometheus) et logging (Loki + Promtail) ; couche 4 GitOps (ArgoCD, structure du dépôt) ; couche 5 application (registre privé, chart Helm, 3 réplicas, base PostgreSQL, CronJobs) ; flux de déploiement progressif et scénario de rollback ; namespaces et RBAC ; stockage EFS ; dépendances de déploiement ; réplication ; récapitulatif des ressources.

À retenir pour le Jalon 1 : le schéma montre `kube-1` (control plane + worker), `kube-2` et `kube-3` (workers), l'EFS monté sur les 3 nœuds (`/mnt/efs → /data`), et l'IP publique stable sur `kube-1` comme point d'entrée.

## 4. `docs/MILESTONES.md` — 6 jalons sur 6 semaines

Phase 1 (semaines 1-3) : Jalon 1 Infrastructure, Jalon 2 Ingress/HTTPS, Jalon 3 Sécurité/OIDC. Phase 2 (semaines 3-4) : Jalon 4 Monitoring/Logging, Jalon 5 GitOps. Phase 3 (semaines 5-6) : Jalon 6 Application. Contient aussi les critères de succès, la démo finale, des comparatifs Nginx/Traefik, Keycloak/Dex, etc., et trois « profils » de stack.

Son **Jalon 1** : playbooks Ansible, 3 nœuds, kubelet/kubeadm, **montage EFS**, **réseau (NodePort, DNS sslip.io)**. Livrables : repo avec playbooks, cluster reproductible, documentation du provisioning, EFS monté sur tous les nœuds. Notre implémentation couvre ces points (sauf `efs_dns` à renseigner et l'exécution réelle).

## 5. `docs/kube-project.pdf` — le sujet (non lu)

Fichier de 1 259 998 octets, 48 flux internes. L'outil de lecture a besoin de `poppler` (`brew install poppler`) ; l'extraction de texte brute a échoué (flux compressés/encodés autrement). **À recouper** : le PDF peut contenir l'identifiant de l'EFS, l'URL du portail SSO, les noms exacts de ressources et des exigences que les résumés ont pu omettre.

---

## 6. Incohérences entre documents (à connaître)

| # | Incohérence | Détail | Traitement |
| --- | --- | --- | --- |
| 1 | **Dex absent** | Le cadrage et le chapitre 15 imposent Dex fédéré à Keycloak. `ARCHITECTURE.md`, `TECH_CHOICES_SUMMARY.md` et la mémoire ne parlent que de Keycloak (« OIDC direct ») | Variable `oidc_issuer_url` pointe vers `https://dex.<domaine>` ; Dex à ajouter au J4 |
| 2 | Deux numérotations de jalons | `MILESTONES.md` : 6 jalons. `cadrage.md` : J0 à J9 | Nous suivons le cadrage (J1 = cluster) |
| 3 | Version de Kubernetes | `ARCHITECTURE.md` dit « v1.28+ » ; `ValidatingAdmissionPolicy` n'est GA qu'à partir de 1.30 | Kubernetes **1.31** choisi |
| 4 | Type d'instance | `ARCHITECTURE.md` suppose `t3.xlarge` ; réalité `t4g.medium` (arm64, 2 vCPU, 4 Gio) | Documenté dans l'ADR 0003 |
| 5 | Ports d'exposition | `ARCHITECTURE.md` : « NodePort » sur 80/443 ; mais le NodePort Kubernetes par défaut est 30000-32767 | Plage étendue (ADR 0002) |
| 6 | Date de deadline | La mémoire écrit « 2026-02-01 à 2026-02-07 » alors que la date actuelle est octobre 2026 : il s'agit de **février 2027** | À corriger dans la mémoire |
| 7 | Namespace de Traefik | `ARCHITECTURE.md` le place dans `kube-system` (couche 1) puis dans `infrastructure` (section namespaces) | À trancher au J2 |
| 8 | Dashboard | `07-dashboard.md` présente Headlamp comme « Microsoft/CNCF sandbox » alors que `MILESTONES.md` dit « Kinvolk (AWS) » | Détail sans impact ; Headlamp est un projet Kubernetes SIG UI |
| 9 | Base de données | `ARCHITECTURE.md` mentionne PostgreSQL/MySQL sans trancher ; dépend de l'application MyEpitech | À décider après analyse du `docker-compose.yml` |

---

## 7. Les 17 chapitres de `docs/cours/` — résumé de chacun

Chaque chapitre suit le plan : *Pourquoi ce chapitre* / concepts / options / exemples / points de vigilance / *À retenir pour la soutenance*. Le symbole ⚠ indique « imposé par le sujet ».

| # | Chapitre | Idées essentielles |
| --- | --- | --- |
| 01 | Fondamentaux | Control plane (apiserver, etcd, scheduler, controller-manager) vs worker (kubelet, kube-proxy, CNI). **Réconciliation** : état désiré vs réel, base de GitOps. Objets (Pod, Deployment, StatefulSet, Service, ConfigMap, Secret, PV/PVC, Namespace...). **Labels standards `app.kubernetes.io/*` imposés**. Requests/limits obligatoires. Probes : liveness (redémarre), readiness (retire du Service), startup. Anti-affinité `requiredDuringScheduling` avec `topologyKey: kubernetes.io/hostname` |
| 02 | **Ansible** ⚠ | Ce que le playbook doit couvrir (accès SSM, prérequis système, kubeadm, init, join, CNI, EFS, bootstrap GitOps) ; structure conseillée ; **critère d'évaluation = reproductibilité et idempotence** ; ne jamais mettre d'IP publique de worker ; les VM s'arrêtent la nuit. *C'est le chapitre dont découle notre code.* |
| 03 | Ingress / Gateway API | Ingress (Nginx, Traefik) vs Gateway API ; exposition par NodePort ; `sslip.io` résout `a-b-c-d.sslip.io` → `a.b.c.d` sans DNS ; chaque outil aura un sous-domaine |
| 04 | HTTPS ⚠ | cert-manager (ClusterIssuer, Certificate, ACME). **HTTP-01 est le seul challenge viable** (DNS-01 impossible sur sslip.io). Utiliser l'issuer *staging* pour tester (rate limit Let's Encrypt). Redirection HTTP → HTTPS |
| 05 | Secrets | Base64 ≠ chiffrement. Sealed Secrets (clé privée à sauvegarder) vs External Secrets (source externe, rien à perdre au rebuild). **Aucun secret en clair dans Git** |
| 06 | Stockage EFS ⚠ | StorageClass/PV/PVC ; EFS = NFS multi-nœuds, accès RWX ; deux options : driver CSI `efs.csi.aws.com` (dynamique, recommandé) ou montage NFS via Ansible + PV statique. Test de persistance : insérer, supprimer le pod, vérifier. Attention aux droits UNIX |
| 07 | Dashboard | kubernetes-dashboard (OIDC via `oauth2-proxy`) vs Headlamp (OIDC plus direct). Droits RBAC minimaux |
| 08 | Monitoring | Collecte (exporters), stockage (TSDB), visualisation/alerte. kube-prometheus-stack (CRDs `ServiceMonitor`, `PrometheusRule`) vs VictoriaMetrics. **Une alerte doit réellement se déclencher en démo** |
| 09 | Logging ⚠ | Loki imposé : indexe les labels, pas le contenu ; LogQL ; agent Promtail ou Alloy ; datasource Grafana |
| 10 | GitOps ⚠ Kustomize | Git = source de vérité, réconciliation, base/overlays Kustomize, ArgoCD (UI, sync/health) vs Flux ; **bootstrap** : l'opérateur s'installe une fois (par Ansible) puis se gère lui-même (app of apps) |
| 11 | Helm ⚠ | Conversion docker-compose → chart ; chart officiel (Bitnami) pour la base ; `_helpers.tpl` pour les labels ; `existingSecret` ; Helm (templating) vs Kustomize (patches) |
| 12 | CronJob ⚠ | `schedule`, `concurrencyPolicy`, `restartPolicy: OnFailure`. Besoin réel = sauvegarde de la base. Démo : `kubectl create job --from=cronjob/...` |
| 13 | Registre privé ⚠ | ECR, Harbor, registry:2, ghcr.io ; `imagePullSecrets` ; ECR + rôle IAM d'instance évite un secret statique |
| 14 | Admission ⚠ | `ValidatingAdmissionPolicy` + `Binding`, CEL (`object`, `oldObject`, `request`). `validationActions` : Deny/Warn/Audit. Règles : limits obligatoires, labels obligatoires, registre autorisé. Exige K8s ≥ 1.30 pour GA |
| 15 | OIDC ⚠ | Keycloak = IdP (comptes, groupes) ; **Dex = fédérateur**, point central consommé par tous les outils ; flags apiserver `--oidc-*` **à passer au `kubeadm init`** ; `kubectl oidc-login` ; compte de secours non-OIDC |
| 16 | HA et rollout ⚠ | 3 ingrédients : réplicas répartis, readiness fiable, `RollingUpdate` avec `maxUnavailable: 0`. Version défaillante simulée par variable d'environnement ; GitOps déclenche par commit |
| 17 | Bonus | RBAC fin, `kube-rbac-proxy`, scan Helm/`securityContext`, NetworkPolicy (le CNI doit les supporter → raison du choix de Calico), images légères, zéro-downtime prouvé, upgrade du cluster |

### Lien direct entre les chapitres et notre code

| Chapitre | Où dans le code |
| --- | --- |
| 02 Ansible | Tout `ansible/` |
| 15 OIDC (« à passer au kubeadm init ») | `kubeadm-config.yml.j2`, bloc `{% if oidc_enabled %}` |
| 17 NetworkPolicy (CNI compatible) | Choix de Calico dans le rôle `cni` |
| 06 EFS option B (montage NFS par Ansible) | Rôle `efs` |
| 03 NodePort | `node_port_range` et ADR 0002 |
| 01 labels/probes | Pas encore (jalon application) |
