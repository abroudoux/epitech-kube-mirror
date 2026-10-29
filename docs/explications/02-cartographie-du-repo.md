# 02 — Cartographie exhaustive du dépôt

Chaque dossier et chaque fichier, sans exception. Colonne **État Git** : `suivi` = déjà dans l'historique de `develop` ; `nouveau` = créé dans cette session, non commité ; `modifié` = suivi mais modifié non commité.

Branche courante : `feat/ansible-cluster-provisioning` (créée depuis `develop`, commit de base `5494943`).

## Arborescence complète

```text
kube/
├── .git/                                   (métadonnées Git)
├── Taskfile.yml                            modifié
├── scripts/
│   └── bootstrap-controller.sh             nouveau
├── ansible/                                nouveau (tout le dossier)
│   ├── .gitignore
│   ├── ansible.cfg
│   ├── requirements.yml
│   ├── inventories/
│   │   └── production/
│   │       ├── hosts.yml
│   │       └── group_vars/
│   │           └── all.yml
│   ├── playbooks/
│   │   ├── site.yml
│   │   ├── verify.yml
│   │   └── destroy.yml
│   └── roles/
│       ├── common/
│       │   ├── defaults/main.yml
│       │   ├── handlers/main.yml
│       │   └── tasks/main.yml
│       ├── control_plane/
│       │   ├── tasks/main.yml
│       │   └── templates/kubeadm-config.yml.j2
│       ├── worker/
│       │   └── tasks/main.yml
│       ├── cni/
│       │   ├── defaults/main.yml
│       │   └── tasks/main.yml
│       └── efs/
│           └── tasks/main.yml
└── docs/
    ├── ARCHITECTURE.md                     suivi
    ├── MILESTONES.md                       suivi
    ├── TECH_CHOICES_SUMMARY.md             suivi
    ├── kube-project.pdf                    suivi
    ├── cadrage/
    │   └── cadrage.md                      suivi
    ├── cours/                              suivi
    │   ├── README.md
    │   └── 01 … 17 (17 chapitres)
    ├── decisions/                          nouveau
    │   ├── 0001-ansible-depuis-kube-1.md
    │   ├── 0002-exposition-nodeport-80-443.md
    │   └── 0003-socle-technique-cluster.md
    ├── procedures/                         nouveau
    │   └── provisioning.md
    └── explications/                       nouveau (ce dossier)
        ├── README.md
        └── 01 … 08
```

Il n'y a **pas** de dossier `infrastructure/` ni `application/` : ils sont prévus par le cadrage (§11) mais pas encore créés.

---

## Racine

### `.git/`
Le dépôt Git. Contient l'historique, les branches (`main`, `develop`, `arthur-courses`, `feat/ansible-cluster-provisioning`) et le remote `origin` = `git@github.com:EpitechMscProPromo2027/T-CLO-901-REN-9-1-kube-1.git` (dépôt de l'organisation Epitech, privé).

### `Taskfile.yml` — modifié
Lanceur de tâches ([Task](https://taskfile.dev)). Version 3. Contient 3 tâches : `login`, `connect` (déjà présentes, commit `61ed059`) et `ansible-check` (ajoutée). Détail ligne par ligne dans le document 07. Les tâches `ssh-key`, `ssh-bootstrap`, `ansible-setup`, `ansible-ping`, `cluster` et `cluster-destroy` ont existé brièvement pendant cette session puis ont été retirées car elles reposaient sur des accès AWS interdits.

---

## `scripts/`

### `scripts/bootstrap-controller.sh` — nouveau
Script bash à exécuter **une seule fois sur `kube-1`** pour en faire le contrôleur Ansible : installe `ansible-core` et `git`, installe les collections `community.general` et `ansible.posix`, génère la clé SSH `~/.ssh/kube_ed25519` et affiche la clé publique à déposer sur `kube-2` et `kube-3`. Rendu exécutable (`chmod +x`). Détail dans le document 07.

---

## `ansible/` — le provisionnement (Jalon 1)

### `ansible/.gitignore`
Une ligne : `*.retry`. Ansible peut écrire des fichiers `.retry` listant les hôtes en échec ; ils ne doivent pas être versionnés. (En pratique `ansible.cfg` désactive déjà leur création : double sécurité.)

### `ansible/ansible.cfg`
Configuration d'Ansible pour ce dossier : chemin de l'inventaire, chemin des rôles, désactivation de la vérification des clés d'hôte, élévation de privilèges (`sudo`) par défaut, pipelining SSH. Détail dans le document 05.

### `ansible/requirements.yml`
Liste des collections Ansible requises : `community.general` (module `modprobe`) et `ansible.posix` (modules `sysctl` et `mount`). S'installe avec `ansible-galaxy collection install -r requirements.yml`.

### `ansible/inventories/production/hosts.yml`
L'inventaire : quelles machines, dans quels groupes (`control_plane`, `workers`, et le groupe parent `k8s`), avec leur IP privée. `kube-1` est en `ansible_connection: local`.

### `ansible/inventories/production/group_vars/all.yml`
Toutes les variables communes : utilisateur et clé de connexion, version de Kubernetes, réseaux (pods et services), IP publique et domaine `sslip.io`, plage NodePort, EFS, paramètres OIDC.

### `ansible/playbooks/site.yml`
Playbook principal. Enchaîne les rôles dans l'ordre : `common` → `control_plane` → `worker` → `cni` → `efs`, puis importe `verify.yml`.

### `ansible/playbooks/verify.yml`
Vérifie que le cluster est sain : attend que tous les nœuds soient `Ready`, affiche l'état des nœuds et des pods.

### `ansible/playbooks/destroy.yml`
Remet les nœuds à zéro : `kubeadm reset`, suppression de la config CNI et de l'état, vidage des règles iptables. Permet de rejouer `site.yml` à partir de rien (démo du sujet).

### `ansible/roles/common/` — préparation de chaque nœud
- `defaults/main.yml` : une variable `k8s_rpm_repo`, l'URL du dépôt RPM de Kubernetes construite à partir de `k8s_version`.
- `handlers/main.yml` : le handler `restart containerd`, déclenché si la config de containerd change.
- `tasks/main.yml` : désactive le swap, charge les modules noyau, règle sysctl, installe les paquets (dont `containerd`, `nfs-utils`, `iptables-nft`), configure le dépôt Kubernetes, installe `kubelet`/`kubeadm`/`kubectl`, configure containerd et kubelet.

### `ansible/roles/control_plane/` — initialisation du cluster sur kube-1
- `templates/kubeadm-config.yml.j2` : modèle Jinja2 du fichier de configuration de `kubeadm init` (deux documents YAML : `InitConfiguration` et `ClusterConfiguration`).
- `tasks/main.yml` : dépose la config, lance `kubeadm init`, copie le kubeconfig pour `ec2-user`, génère la commande de jointure et la mémorise comme variable.

### `ansible/roles/worker/` — jointure des workers
- `tasks/main.yml` : une seule tâche, `kubeadm join`, avec la commande générée sur `kube-1`.

### `ansible/roles/cni/` — réseau des pods
- `defaults/main.yml` : `calico_version: v3.28.2`.
- `tasks/main.yml` : télécharge les manifestes Calico, adapte le CIDR des pods, les applique, attend les CRDs.

### `ansible/roles/efs/` — stockage partagé
- `tasks/main.yml` : vérifie que `efs_dns` est renseigné, crée le point de montage `/mnt/efs`, monte l'EFS en NFS 4.1 de façon persistante.

---

## `docs/` — la documentation

### Fichiers à la racine de `docs/`

| Fichier | Rôle |
| --- | --- |
| `ARCHITECTURE.md` (35 Ko, 680 lignes) | Schémas ASCII de l'architecture cible : cluster, couches (ingress, sécurité, monitoring, GitOps, application), flux de déploiement, namespaces, stockage EFS, ressources |
| `MILESTONES.md` (442 lignes) | Découpage en 6 jalons sur 6 semaines, briques techniques, livrables, critères de succès, démo finale, comparatifs d'outils à choisir |
| `TECH_CHOICES_SUMMARY.md` (173 lignes) | Les 6 choix techniques retenus (2026-10-02), ressources, planning conseillé |
| `kube-project.pdf` (1,2 Mo) | Le sujet officiel. **Non lu pendant cette session** (outil de lecture PDF manquant) |

### `docs/cadrage/cadrage.md` (415 lignes)
Cadrage de l'équipe : objectifs, contraintes imposées, périmètre, décisions à formaliser, responsabilités (PIL, INF, SEC, OPS, APP), RACI, jalons J0-J9 avec critères de passage, organisation des dépôts, définition de « terminé », documentation attendue, scénario de démo, risques, bonus, checklist de points à compléter.

### `docs/cours/` — supports de révision (suivis)
Le `README.md` plus 17 chapitres numérotés. Chacun couvre un bloc de compétences du sujet. Le contenu de chaque chapitre est résumé dans le document 03.

| Fichier | Sujet |
| --- | --- |
| `README.md` | Index et mode d'emploi du cours |
| `01-kubernetes-fondamentaux.md` | Architecture K8s, objets, labels, requests/limits, probes, affinité |
| `02-ansible-provisioning.md` | Provisionner le cluster avec Ansible et kubeadm |
| `03-ingress-gateway-api.md` | Ingress (Nginx/Traefik) vs Gateway API, NodePort, sslip.io |
| `04-https-cert-manager.md` | TLS avec cert-manager et Let's Encrypt (HTTP-01) |
| `05-secrets-configmaps.md` | Secrets, ConfigMaps, Sealed Secrets vs External Secrets |
| `06-storage-efs.md` | PV/PVC/StorageClass sur EFS |
| `07-dashboard.md` | kubernetes-dashboard vs Headlamp |
| `08-monitoring.md` | kube-prometheus-stack vs VictoriaMetrics |
| `09-logging.md` | Loki + Promtail/Alloy |
| `10-gitops-kustomize.md` | Kustomize, ArgoCD vs FluxCD |
| `11-helm.md` | Conversion docker-compose → chart Helm |
| `12-cronjob.md` | CronJob (sauvegarde) |
| `13-registre-prive.md` | Registre d'images privé authentifié |
| `14-admission-policy.md` | ValidatingAdmissionPolicy (CEL) |
| `15-oidc-dex-keycloak.md` | OIDC via Dex fédéré à Keycloak |
| `16-haute-disponibilite-rollout.md` | Réplicas, anti-affinité, rolling update |
| `17-bonus-securite.md` | RBAC, kube-rbac-proxy, NetworkPolicy, sécurité Helm |

### `docs/decisions/` — décisions d'architecture (ADR, nouveau)
- `0001-ansible-depuis-kube-1.md` : pourquoi Ansible tourne sur `kube-1`.
- `0002-exposition-nodeport-80-443.md` : pourquoi la plage NodePort est étendue à 80-32767.
- `0003-socle-technique-cluster.md` : OS, architecture, runtime, version, CNI, taints, OIDC, impact capacité.

### `docs/procedures/provisioning.md` (nouveau)
Procédure pas à pas : prérequis, bootstrap du contrôleur, provisionner, vérifier, reconstruire, diagnostic.

### `docs/explications/` (nouveau)
Ce dossier : 9 fichiers (README + 01 à 08).

---

## Ce qui est volontairement absent

| Absent | Pourquoi |
| --- | --- |
| `infrastructure/` (Kustomize) | Jalons suivants (GitOps) |
| `application/` (Helm + Kustomize) | Jalon application |
| `README.md` à la racine | Le cadrage le prévoit (§11), pas encore écrit |
| `.gitignore` à la racine | Pas encore nécessaire (aucun secret ni artefact local) ; à ajouter avant de manipuler des secrets |
| Fichiers de secrets, clés | Interdit par le sujet (« aucun secret en clair ») ; la clé SSH est générée **sur kube-1**, jamais dans le dépôt |

## Fichiers utiles hors dépôt

| Chemin | Rôle |
| --- | --- |
| `~/.aws/config` | Profil AWS `kubequest` (SSO) créé par `aws configure sso` |
| `~/.aws/sso/cache/` | Jetons SSO temporaires |
| `~/.claude/projects/-Users-abroudoux-dev-epitech-kube/memory/` | Mémoire du projet pour Claude Code (jalons, deadline, choix techniques) |
| `~/.ssh/kube_ed25519` **sur kube-1** (futur) | Clé privée d'Ansible vers les workers |
