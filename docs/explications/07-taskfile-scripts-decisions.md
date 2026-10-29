# 07 — Taskfile, script de bootstrap et décisions (ADR)

## 1. `Taskfile.yml` ligne par ligne

[Task](https://taskfile.dev) est un lanceur de commandes (alternative moderne à Make) configuré en YAML. Installé sur ta machine dans `/opt/homebrew/bin/task`. `task --list` affiche les tâches ayant une `desc`.

```yaml
version: '3'

vars:
  AWS_PROFILE: '{{.AWS_PROFILE | default "kubequest"}}'
  AWS_REGION: '{{.AWS_REGION | default "eu-north-1"}}'
  NODE: '{{.NODE | default "kube-1"}}'
```

- `version: '3'` : version du format Taskfile.
- `vars` : variables globales. La syntaxe `{{.X | default "..."}}` est du **template Go** : si la variable `X` est déjà définie (par l'environnement ou la ligne de commande, ex. `task connect NODE=kube-2`), on la garde, sinon on prend la valeur par défaut. Le point (`.AWS_PROFILE`) désigne la valeur existante.
- Défauts : profil `kubequest`, région `eu-north-1` (région des instances, pas celle du SSO), nœud `kube-1`.

### Tâche `login`

```yaml
login:
  desc: Renouvelle la session AWS IAM Identity Center
  cmds:
    - aws sso login --profile "{{.AWS_PROFILE}}"
```
Ouvre le navigateur pour s'authentifier et met à jour les jetons SSO (voir document 04). À relancer quand les identifiants expirent (erreur « Token has expired »).

### Tâche `connect`

```yaml
connect:
  desc: Ouvre une session SSM sur un nœud Kubernetes
  vars:
    INSTANCE_ID:
      sh: |
        case "{{.NODE}}" in
          kube-1) echo i-020d7cbfd7d0c1232 ;;
          kube-2) echo i-0f4d53ef42139ad6a ;;
          kube-3) echo i-0ffe3e1672f7a85f5 ;;
          *)
            echo "NODE doit être kube-1, kube-2 ou kube-3" >&2
            exit 1
            ;;
        esac
  cmds:
    - aws ssm start-session --profile "{{.AWS_PROFILE}}" --region "{{.AWS_REGION}}" --target "{{.INSTANCE_ID}}"
```

- `vars.INSTANCE_ID.sh` : variable **dynamique** calculée par un script shell (`case`) qui traduit le nom du nœud en ID d'instance EC2. Si `NODE` est inconnu, le script écrit une erreur sur stderr et sort en code 1, ce qui fait échouer la tâche avant tout appel AWS.
- La commande finale ouvre un shell sur l'instance via SSM. Elle nécessite `session-manager-plugin` et des identifiants valides. Le shell s'ouvre avec l'utilisateur `ssm-user` (par défaut de Session Manager), **pas** `ec2-user` : pour passer à `ec2-user`, on peut faire `sudo su - ec2-user`. (À vérifier lors de la première connexion.)
- Les IDs d'instance sont **codés en dur** dans ce seul endroit : si les instances étaient recréées, il faudrait les mettre à jour ici. L'inventaire Ansible, lui, n'utilise que les IP privées.

Usage : `task connect` (kube-1), `task connect NODE=kube-2`.

### Tâche `ansible-check`

```yaml
ansible-check:
  desc: Vérifie la syntaxe des playbooks (en local)
  dir: ansible
  cmds:
    - ansible-playbook playbooks/site.yml --syntax-check
```
`dir: ansible` change de répertoire avant d'exécuter (nécessaire pour qu'Ansible lise `ansible/ansible.cfg`). `--syntax-check` analyse tous les fichiers (rôles inclus) sans se connecter à aucune machine : détecte les erreurs YAML/structure, **pas** les erreurs de logique ou de variable manquante.

### Tâches supprimées (historique utile)

Pendant la session, un premier jeu de tâches existait : `ssh-key`, `ssh-bootstrap` (déposait la clé via `aws ssm send-command`), `ansible-setup`, `ansible-ping`, `cluster`, `cluster-destroy`. Elles ont été retirées car `ssh-bootstrap` repose sur `SendCommand` (refusé) et les autres supposaient qu'Ansible tourne sur le Mac. Les commandes équivalentes se lancent désormais **sur kube-1** (`ansible k8s -m ping`, `ansible-playbook playbooks/site.yml`...). On pourrait y ajouter des tâches, mais elles s'exécuteraient sur le Mac : sans intérêt ici.

---

## 2. `scripts/bootstrap-controller.sh` ligne par ligne

```bash
#!/usr/bin/env bash
set -euo pipefail
```
- `#!/usr/bin/env bash` : interpréteur.
- `set -e` : s'arrête à la première commande en échec ; `-u` : erreur si on utilise une variable non définie ; `-o pipefail` : un pipeline échoue si n'importe quelle commande du pipe échoue.

```bash
sudo dnf install -y ansible-core git
ansible-galaxy collection install community.general ansible.posix
```
Installe Ansible (paquet `ansible-core` d'Amazon Linux 2023) et git, puis les deux collections nécessaires. Les collections s'installent dans `~/.ansible/collections` de l'utilisateur courant (donc `ec2-user` s'il est connecté sous ce nom ; si on lance le script en `ssm-user`, elles iront chez `ssm-user` — **le script doit être lancé en `ec2-user`**, qui sera aussi l'utilisateur d'`ansible-playbook`).

```bash
KEY=~/.ssh/kube_ed25519
mkdir -p ~/.ssh && chmod 700 ~/.ssh
[ -f "$KEY" ] || ssh-keygen -t ed25519 -N "" -f "$KEY"
```
Crée `~/.ssh` (droits 700 exigés par SSH), puis génère une paire de clés **ed25519** (algorithme moderne, clés courtes) **sans mot de passe** (`-N ""`) **seulement si elle n'existe pas** (`[ -f ... ] ||`) : le script est rejouable sans écraser la clé. Sans mot de passe parce qu'Ansible doit se connecter de façon non interactive.

```bash
echo "=== Clé publique à ajouter dans ~/.ssh/authorized_keys de kube-2 ET kube-3 ==="
cat "$KEY.pub"
```
Affiche la clé publique (une ligne `ssh-ed25519 AAAA... ec2-user@ip-10-0-0-56`) à coller sur les workers :
```bash
# sur kube-2 et kube-3 (via task connect NODE=...), en ec2-user
mkdir -p ~/.ssh && chmod 700 ~/.ssh
echo '<ligne ssh-ed25519 ...>' >> ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
```

**Sécurité** : la clé privée ne quitte jamais kube-1 ; elle n'est pas dans le dépôt. Elle donne accès (en `ec2-user`, qui a sudo) aux deux workers : un compromis de kube-1 compromet donc tout le cluster — ce qui est de toute façon vrai puisque kube-1 est le control plane.

---

## 3. Les trois ADR (`docs/decisions/`)

Un **ADR** (Architecture Decision Record) note une décision : contexte, options, choix, conséquences. Le cadrage (§12) impose de conserver toute décision structurante.

### ADR 0001 — Ansible s'exécute depuis kube-1
- **Contexte** : rôle IAM restreint, pas de port 22, pas de key pair.
- **Options** : plugin `aws_ssm` (refusé), SSH sur SSM (refusé), Ansible sur kube-1 (retenu).
- **Conséquences** : une étape manuelle de bootstrap (dépôt de clé), mais reproductible ; compatible redémarrage.
- Explication complète dans le document 04, section 5.

### ADR 0002 — Traefik en NodePort 80/443
- **Contexte** : sujet impose NodePort ; security group n'ouvre que 80/443.
- **Décision** : `--service-node-port-range=80-32767` sur l'apiserver ; Service Traefik avec `nodePort: 80` et `nodePort: 443`.
- **Mécanisme** : un Service NodePort fait écouter `kube-proxy` (règles iptables/nftables) sur le port choisi **de chaque nœud** ; le trafic reçu sur `<IP de n'importe quel nœud>:80` est redirigé vers les pods du Service. Avec la plage étendue, le port 80 devient un NodePort valide.
- **Risque** : allocation automatique d'un NodePort sur un port système (6443, 10250, 2379, 2380...) → toujours fixer `nodePort`.
- **Alternatives non retenues** : `hostPort` ou `hostNetwork` pour Traefik (contourne le NodePort exigé par le sujet), proxy HAProxy/nginx devant (composant supplémentaire).

### ADR 0003 — Socle technique du cluster
Tableau des choix (Amazon Linux 2023, arm64, containerd, Kubernetes 1.31, Calico, kube-1 control plane + worker, IP privées, OIDC Dex/Keycloak) et impact de capacité.

Calcul de capacité à retenir : 3 × (2 vCPU, 4 Gio) = 6 vCPU, 12 Gio ; moins ce que consomment le système et kubelet (≈ 0,5 Gio/nœud). Budget demandé par `ARCHITECTURE.md` : ≈ 3,5 CPU et 5,8 Gio de *requests* → il reste de la marge sur le papier, mais Keycloak (≈ 0,5-1 Gio réels), Prometheus et Loki sont gourmands en pratique et `kube-1` porte en plus le control plane (etcd + apiserver ≈ 1 Gio).

---

## 4. `docs/procedures/provisioning.md` — mode d'emploi

C'est le résumé opérationnel (à dérouler pour de vrai) : prérequis, bootstrap du contrôleur, provisionnement, vérification, reconstruction, tableau de diagnostic. Il doit rester à jour : le cadrage (§12) exige « reproductible à partir de la documentation ».
