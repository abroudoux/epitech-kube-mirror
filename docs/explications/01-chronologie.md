# 01 — Chronologie : tout ce qui a été fait

Ce document raconte dans l'ordre ce qui s'est passé, avec le **pourquoi** de chaque étape et ce que chaque découverte a changé. Les erreurs et impasses sont conservées : elles expliquent les choix finaux.

## Partie A — Avant cette session (historique Git)

Le dépôt existait déjà avec 7 commits sur `develop` (voir `git log`). Dans l'ordre chronologique :

| Date | Commit | Contenu |
| --- | --- | --- |
| 2026-09-17 | `c4947b8` `feat: upload projet.pdf` | Ajout du sujet `kube-project.pdf` (1,2 Mo) |
| 2026-09-17 | `f2d1b50` `docs: add project framing` | `docs/cadrage/cadrage.md` (415 lignes) : objectifs, contraintes, RACI, jalons J0-J9, risques |
| 2026-09-22 | `840eb56` `chore: upload courses` | Les 17 chapitres de `docs/cours/` + son `README.md` (1661 lignes) |
| 2026-10-01 | `61ed059` `feat: add AWS SSM connection tasks` | Premier `Taskfile.yml` : tâches `login` et `connect` |
| 2026-10-02 | `3020627` `docs: enrichir le tableau des jalons` | Précisions dans le tableau des jalons du cadrage |
| 2026-10-02 | `61b3125` `chores: documents` | `ARCHITECTURE.md`, `MILESTONES.md`, `TECH_CHOICES_SUMMARY.md` (à la racine) |
| 2026-10-02 | `5494943` `chores: update documents` | Déplacement de ces 3 fichiers et du PDF dans `docs/` (renommages purs, 0 ligne modifiée) |

Branches existantes : `main` (pointe sur `8e3e30c`), `develop`, et `arthur-courses`, qui porte des commits propres (`dc5b0fc` `cours: arthur courses`, `18336da` `update`, `a298838` `wip`) absents de `develop`. Je n'ai pas inspecté leur contenu. Les mêmes existent sur le remote `origin` (`EpitechMscProPromo2027/T-CLO-901-REN-9-1-kube-1`).

Mémoire du projet (hors dépôt, dans le dossier mémoire de Claude Code) : jalons, échéance début février 2027, et les 6 choix techniques.

## Partie B — Cette session

### Étape 1 — Exploration complète du projet

Lecture de tous les fichiers : `Taskfile.yml`, les 4 documents de `docs/`, le cadrage, le README et les 17 chapitres des cours.

**Le PDF du sujet n'a pas pu être lu** : l'outil de lecture a besoin de `pdftoppm` (paquet `poppler`) qui n'est pas installé, et les autres méthodes d'extraction (Quartz, `pypdf`, décompression brute) ont échoué. Tout ce que nous savons du sujet vient donc des documents qui le résument (cadrage et cours). Piste : `brew install poppler`.

Constat de l'exploration : le dépôt ne contenait que de la documentation et un `Taskfile.yml`. Aucun code d'infrastructure.

Incohérences relevées (détaillées dans le document 03) : Dex absent des documents d'architecture alors que le sujet l'impose ; deux numérotations de jalons différentes ; version de Kubernetes ; CNI non choisi.

### Étape 2 — Premier jet du code Ansible (hypothèses fausses)

Premier squelette écrit avec trois hypothèses :
1. Les nœuds tournent sous **Ubuntu** (`apt`, utilisateur `ubuntu`).
2. Ansible tourne **depuis le Mac**, en SSH tunnelé dans SSM (`ProxyCommand aws ssm start-session ... AWS-StartSSHSession`).
3. La clé SSH peut être déposée via `aws ssm send-command`.

Ces trois hypothèses se sont révélées **fausses** (étapes 5 à 7).

### Étape 3 — Installation des outils sur le Mac

`ansible` et `aws` n'étaient pas installés. Installés avec Homebrew : `brew install ansible awscli` (réussi). Le plugin `session-manager-plugin` est un cask qui exécute un installateur `.pkg` avec `sudo` : il a échoué car l'environnement n'a pas de terminal pour saisir le mot de passe. Installé ensuite par l'utilisateur dans son propre terminal.

### Étape 4 — Configuration de l'accès AWS (SSO)

Le profil `kubequest` n'existait pas (`~/.aws` absent). Il a fallu le créer avec `aws configure sso --profile kubequest`.

Erreurs rencontrées et leçons :

| Erreur | Cause | Leçon |
| --- | --- | --- |
| `Could not connect to the endpoint URL: oidc.eu-nort.amazonaws.com` | Faute de frappe sur la région (`eu-nort`) | Le CLI construit l'URL `oidc.<région>.amazonaws.com` à partir de la région saisie |
| `InvalidRequestException` sur `RegisterClient` avec `eu-north-1` | **Mauvaise région pour l'Identity Center** | La région du SSO n'est pas forcément celle des instances |

Résolution : un `curl` sur la page du portail `https://d-806767d0f5.awsapps.com/start` a montré la chaîne `eu-west-3` 21 fois et aucune autre région. La région du SSO est donc **`eu-west-3` (Paris)**, alors que les instances sont en **`eu-north-1` (Stockholm)**. Les deux régions coexistent dans la config : `sso_region = eu-west-3` d'un côté, `region = eu-north-1` de l'autre.

Résultat vérifié :
```
Account: 220686507842
Arn: arn:aws:sts::220686507842:assumed-role/AWSReservedSSO_kubequest2-student_3cc8bda687edbb7a/arthur.broudoux@epitech.eu
```

### Étape 5 — Découverte : les VM sont arrêtées

`aws ssm describe-instance-information` ne renvoyait rien. `aws ec2 describe-instances` a montré les 3 instances à l'état `stopped` (les VM sont éteintes chaque soir, contrainte du sujet).

Démarrage avec `aws ec2 start-instances`, attente de l'état `running` (`aws ec2 wait instance-running`) puis 45 secondes. Les 3 sont alors apparues **Online** dans SSM.

### Étape 6 — Découverte : l'OS est Amazon Linux 2023

`describe-instance-information` a répondu `Amazon Linux 2023` pour les 3 nœuds. L'hypothèse Ubuntu était fausse : tout le rôle `common` a dû être réécrit (`apt` → `dnf`, utilisateur `ec2-user`, dépôt RPM de Kubernetes, `/etc/sysconfig/kubelet` à la place de `/etc/default/kubelet`).

### Étape 7 — Découverte : le rôle IAM étudiant est très restreint

Trois appels refusés (`AccessDeniedException`) :

| Appel | Document / action refusé |
| --- | --- |
| `ssm:SendCommand` | Envoi de commandes à distance |
| `ssm:StartSession` avec `AWS-StartNonInteractiveCommand` | Exécution d'une commande unique |
| `ssm:StartSession` avec `AWS-StartSSHSession` | Tunnel SSH |

Seule la session shell interactive par défaut est autorisée (celle de `task connect`). Aussi refusé : `elasticfilesystem:DescribeFileSystems` (donc l'identifiant de l'EFS n'est pas lisible).

Le security group du nœud `kube-1` (`sg-0799ff1be9c7a94c7`) n'autorise Internet que sur les ports **80** et **443** ; tout le trafic interne est autorisé au sein du groupe. Pas de port 22, pas de key pair.

**Conséquence majeure** : Ansible ne peut pas piloter les nœuds depuis le Mac. D'où la décision d'exécuter Ansible **depuis `kube-1`** (ADR 0001).

### Étape 8 — Découverte : les nœuds sont des `t4g.medium` (ARM64)

`describe-instances` : `t4g.medium`, architecture `arm64`, zone `eu-north-1a`, disques de 30 Go. C'est-à-dire 2 vCPU et 4 Gio de RAM par nœud, alors que `ARCHITECTURE.md` supposait des `t3.xlarge`. Conséquences : capacité plus serrée (12 Gio au total) et images de conteneurs obligatoirement compatibles arm64.

Adresses relevées :

| Nœud | ID d'instance | IP privée | IP publique |
| --- | --- | --- | --- |
| kube-1 | `i-020d7cbfd7d0c1232` | `10.0.0.56` | `51.21.34.129` (stable) |
| kube-2 | `i-0f4d53ef42139ad6a` | `10.0.0.93` | aucune |
| kube-3 | `i-0ffe3e1672f7a85f5` | `10.0.0.203` | aucune |

Les noms réels des instances dans AWS sont `ec2-group-51-node-1`, `-node-2`, `-node-3` (le « 51 » est le numéro du groupe).

### Étape 9 — Réécriture pour la réalité

- Inventaire : IP privées, `kube-1` en `ansible_connection: local`.
- `group_vars/all.yml` : utilisateur `ec2-user`, clé `~/.ssh/kube_ed25519`, plus de `ProxyCommand`.
- Rôle `common` : version `dnf`.
- Suppression des tâches `ssh-bootstrap` et `ssh-key` du `Taskfile.yml`.
- Création de `scripts/bootstrap-controller.sh`.

### Étape 10 — Nouvelle branche et complétion du Jalon 1

Création de la branche `feat/ansible-cluster-provisioning` à partir de `develop` (sans worktree : un worktree séparé aurait perdu les fichiers non suivis déjà écrits).

Ajouts :
- `kubeadm-config.yml.j2` complété : SAN du certificat, plage NodePort `80-32767`, `taints: []`, OIDC conditionnel.
- Rôle `efs` (montage NFS 4.1 via `ansible.posix.mount`).
- Rôle `cni` : attente de l'enregistrement des CRDs Calico.
- Playbooks `verify.yml` et mise à jour de `site.yml`.
- Tâche `ansible-check` dans le `Taskfile.yml`.
- Documentation : 3 ADR dans `docs/decisions/` et `docs/procedures/provisioning.md`.

### Étape 11 — Vérifications effectuées

| Vérification | Résultat |
| --- | --- |
| `ansible-playbook playbooks/site.yml --syntax-check` | OK |
| Rendu du template `kubeadm-config.yml.j2` avec `oidc_enabled` à `false` et `true`, lu comme YAML | OK : sans OIDC, seul `service-node-port-range` ; avec OIDC, 5 arguments ; `taints: []` dans les deux cas |

Deux fausses pistes lors de cette vérification, utiles à connaître :
- Le rendu local a d'abord échoué avec `sudo: a password is required` : c'est `become = True` d'`ansible.cfg` qui demandait sudo sur le Mac. Corrigé pour le test avec `ANSIBLE_BECOME=false`.
- Avec `-e oidc_enabled=false`, les arguments OIDC apparaissaient quand même : en ligne de commande, `key=value` passe une **chaîne** (`"false"`), vraie en Jinja. Avec un booléen JSON (`{"oidc_enabled": false}`) le comportement est correct. Dans les vrais fichiers YAML, `false` est un vrai booléen : pas de problème.

### Étape 12 — Correction ultérieure

En relisant le code pour cette documentation : `destroy.yml` appelle `iptables`, qui n'est pas garanti sur Amazon Linux 2023. Le paquet `iptables-nft` a été ajouté à la liste des paquets du rôle `common`.

## Partie C — Ce qui n'a PAS été fait

- Aucune commande n'a été exécutée **sur les nœuds** (ni installation, ni `kubeadm init`).
- Rien n'est commité : tous les fichiers de la branche `feat/ansible-cluster-provisioning` sont non suivis ou modifiés (voir `git status`).
- Le dépôt n'est pas encore sur `kube-1` (privé sur GitHub, donc il faut un token ou une copie manuelle).
- L'identifiant de l'EFS (`efs_dns`) n'est pas renseigné.
- Le PDF du sujet n'a pas été lu.
- Aucun jalon au-delà du J1 n'est commencé (Traefik, cert-manager, Dex/Keycloak...).
- Les mémoires de projet (Claude Code) n'ont pas été mises à jour avec les découvertes (ARM64, restrictions IAM, Amazon Linux).
