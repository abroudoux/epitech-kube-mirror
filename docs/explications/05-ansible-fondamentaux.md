# 05 — Ansible : fondamentaux et configuration du dépôt

Ce document explique les concepts Ansible tels qu'ils sont utilisés ici, puis détaille ligne par ligne `ansible.cfg`, `requirements.yml`, l'inventaire et les variables.

## 1. Les concepts, en une page

**Ansible** est un outil d'automatisation *sans agent* : il se connecte aux machines (SSH par défaut), copie de petits programmes Python (les *modules*), les exécute, récupère le résultat, puis les supprime.

| Concept | Définition | Dans ce dépôt |
| --- | --- | --- |
| **Inventaire** | Liste des machines et de leurs groupes | `inventories/production/hosts.yml` |
| **Variables** | Valeurs paramétrant les tâches, par groupe/hôte | `group_vars/all.yml`, `defaults/main.yml` des rôles |
| **Module** | Unité de travail (`dnf`, `copy`, `command`, `template`...) | Tous les `ansible.builtin.*` / `community.general.*` / `ansible.posix.*` |
| **Tâche (task)** | Un appel de module avec ses arguments | Chaque bloc `- name: ...` |
| **Rôle** | Dossier standardisé regroupant tâches, templates, défauts, handlers | `roles/common`, `control_plane`, `worker`, `cni`, `efs` |
| **Playbook** | Fichier associant des groupes d'hôtes à des rôles/tâches (un *play* par entrée) | `site.yml`, `verify.yml`, `destroy.yml` |
| **Handler** | Tâche déclenchée seulement si une tâche l'a notifiée *et* a changé quelque chose | `restart containerd` |
| **Fait (fact)** | Information collectée automatiquement sur l'hôte (`ansible_default_ipv4`, `ansible_swaptotal_mb`...) | `node_ip`, condition du swap |
| **Collection** | Paquet de modules distribué via Galaxy | `community.general`, `ansible.posix` |
| **Idempotence** | Rejouer ne change rien si l'état voulu est déjà atteint | Garantie par les modules déclaratifs et par `creates:` |
| **Become** | Élévation de privilèges (sudo) | `become = True` dans `ansible.cfg` |

### Idempotence : le critère d'évaluation
Chaque module d'état (`dnf: state=present`, `file: state=directory`, `mount: state=mounted`, `sysctl`, `copy`, `template`) compare l'état réel à l'état voulu et ne agit que s'ils diffèrent (Ansible affiche alors `changed`, sinon `ok`). Les modules impératifs (`command`, `shell`) ne savent pas le faire : on leur ajoute `args: creates: <fichier>` (ne pas exécuter si ce fichier existe) ou `changed_when:`.

### Ordre d'exécution
Un playbook s'exécute **play par play** ; dans un play, **tâche par tâche, sur tous les hôtes en parallèle** (jusqu'à `forks` hôtes), et chaque tâche doit finir sur tous les hôtes avant la suivante. C'est important pour les workers : leur play s'exécute *après* celui du control plane, donc la variable `kubeadm_join_command` existe déjà.

---

## 2. `ansible/ansible.cfg` ligne par ligne

```ini
[defaults]
inventory = inventories/production/hosts.yml
roles_path = roles
host_key_checking = False
retry_files_enabled = False
stdout_callback = default
result_format = yaml
forks = 3

[privilege_escalation]
become = True
become_method = sudo

[ssh_connection]
pipelining = True
```

| Ligne | Effet |
| --- | --- |
| `inventory = ...` | Inventaire utilisé par défaut : plus besoin de `-i` |
| `roles_path = roles` | Où chercher les rôles, relativement au dossier de `ansible.cfg` |
| `host_key_checking = False` | Ne demande pas de confirmer l'empreinte SSH des workers à la première connexion (sinon Ansible bloque). Compromis de sécurité acceptable pour un réseau privé de lab ; doublé dans `ansible_ssh_common_args` |
| `retry_files_enabled = False` | N'écrit pas de fichier `.retry` après un échec |
| `stdout_callback = default` + `result_format = yaml` | Sorties lisibles en YAML (`result_format` remplace l'ancien callback `yaml`, retiré dans les versions récentes d'Ansible) |
| `forks = 3` | Jusqu'à 3 machines en parallèle (on en a 3) |
| `become = True` | Toutes les tâches s'exécutent en root via `sudo` (nécessaire : installer des paquets, écrire dans `/etc`). `ec2-user` a sudo sans mot de passe sur Amazon Linux |
| `become_method = sudo` | Mécanisme d'élévation |
| `pipelining = True` | Exécute les modules en les envoyant sur l'entrée standard de Python au lieu de copier un fichier temporaire : moins d'allers-retours SSH, plus rapide. Nécessite que `requiretty` ne soit pas actif dans sudoers (c'est le cas sur AL2023) |

⚠ **Effet de bord rencontré** : sur le Mac, `become = True` fait demander `sudo` même pour un test local (`localhost`). Pour tester le rendu d'un template en local, on désactive avec la variable d'environnement `ANSIBLE_BECOME=false`.

⚠ `ansible.cfg` n'est lu que si on lance Ansible **depuis le dossier `ansible/`** (ou si `ANSIBLE_CONFIG` est défini). D'où `dir: ansible` dans la tâche `ansible-check`.

## 3. `ansible/requirements.yml`

```yaml
collections:
  - name: community.general
  - name: ansible.posix
```

`ansible-core` (installé par `dnf install ansible-core` sur kube-1) ne contient que les modules de base (`ansible.builtin`). Les modules suivants viennent de collections à installer :

| Module | Collection | Utilisation |
| --- | --- | --- |
| `community.general.modprobe` | `community.general` | Charger `overlay` et `br_netfilter` |
| `ansible.posix.sysctl` | `ansible.posix` | Paramètres noyau réseau |
| `ansible.posix.mount` | `ansible.posix` | Montage de l'EFS |

Installation : `ansible-galaxy collection install -r requirements.yml` (faite aussi par `bootstrap-controller.sh`).

## 4. `ansible/inventories/production/hosts.yml`

```yaml
all:
  children:
    control_plane:
      hosts:
        kube-1:
          ansible_host: 10.0.0.56
          ansible_connection: local
    workers:
      hosts:
        kube-2:
          ansible_host: 10.0.0.93
        kube-3:
          ansible_host: 10.0.0.203
    k8s:
      children:
        control_plane:
        workers:
```

- **Groupes** : `control_plane` (kube-1), `workers` (kube-2, kube-3), et `k8s` qui contient les deux (les tâches communes ciblent `k8s`).
- `ansible_host` : l'adresse à joindre. **IP privées uniquement** : conforme à l'exigence « aucun lien interne ne dépend de l'adresse publique d'un worker ».
- `ansible_connection: local` pour `kube-1` : Ansible n'ouvre pas de SSH vers lui-même, il exécute directement les modules sur la machine où il tourne (puisqu'Ansible tourne *sur* kube-1). Les noms `kube-1`/`kube-2`/`kube-3` sont des **alias Ansible** ; ils ne sont pas résolus par DNS (c'est `ansible_host` qui compte).
- Le nom `kube-1` est utilisé dans `hostvars['kube-1']` par le rôle `worker` : ne pas le renommer sans modifier ce rôle.

## 5. `ansible/inventories/production/group_vars/all.yml` — chaque variable

Les `group_vars/all.yml` s'appliquent à tous les hôtes du groupe `all`.

### Connexion
| Variable | Valeur | Explication |
| --- | --- | --- |
| `ansible_user` | `ec2-user` | Utilisateur par défaut d'Amazon Linux |
| `ansible_ssh_private_key_file` | `~/.ssh/kube_ed25519` | Clé privée **sur kube-1**, générée par le script de bootstrap. La clé publique correspondante doit être dans `~ec2-user/.ssh/authorized_keys` de kube-2 et kube-3 |
| `ansible_ssh_common_args` | `-o StrictHostKeyChecking=no` | Options SSH ajoutées à chaque connexion |

### Kubernetes
| Variable | Valeur | Explication |
| --- | --- | --- |
| `k8s_version` | `"1.31"` | Branche mineure de Kubernetes. Sert à construire l'URL du dépôt RPM (`.../stable:/v1.31/rpm/`). ≥ 1.30 pour `ValidatingAdmissionPolicy` stable |
| `pod_cidr` | `10.244.0.0/16` | Plage d'adresses des pods ; chaque nœud reçoit un sous-bloc |
| `service_cidr` | `10.96.0.0/12` | Plage des IP virtuelles des Services (ClusterIP) — valeur par défaut de kubeadm, rendue explicite |
| `cluster_name` | `kube` | Nom du cluster dans la config kubeadm |
| `node_ip` | `{{ ansible_default_ipv4.address }}` | **Fait Ansible** : IP de l'interface qui porte la route par défaut = IP privée du nœud (`10.0.0.x`). Calculée par nœud, utilisée pour `--node-ip` et `advertiseAddress` |

### Réseau public
| Variable | Valeur | Explication |
| --- | --- | --- |
| `public_ip` | `51.21.34.129` | IP élastique de kube-1 (SAN du certificat, base du domaine) |
| `public_domain` | `51-21-34-129.sslip.io` | Calculé : `public_ip \| replace('.', '-')` + `.sslip.io` |
| `node_port_range` | `80-32767` | Plage NodePort de l'apiserver (voir ADR 0002) |

### EFS
| Variable | Valeur | Explication |
| --- | --- | --- |
| `efs_dns` | `""` | **À renseigner** (`fs-xxxx.efs.eu-north-1.amazonaws.com`) ; le rôle `efs` refuse de s'exécuter si vide |
| `efs_mount_point` | `/mnt/efs` | Point de montage |

### OIDC
| Variable | Valeur | Explication |
| --- | --- | --- |
| `oidc_enabled` | `false` | Interrupteur : ajoute les flags OIDC à l'apiserver |
| `oidc_issuer_url` | `https://dex.{{ public_domain }}` | Adresse de Dex (non encore déployé) |
| `oidc_client_id` | `kubernetes` | Identifiant du client OIDC côté Dex |

⚠ **Piège connu** : activer `oidc_enabled` *après* l'init demande de modifier le manifeste statique de l'apiserver (`/etc/kubernetes/manifests/kube-apiserver.yaml`) ou de refaire un `kubeadm init` ; c'est pourquoi le sujet insiste sur « planifier l'OIDC tôt ». Le plus propre est de reconstruire le cluster avec `oidc_enabled: true` quand Dex sera prêt (`destroy.yml` puis `site.yml`), ce qui est justement le scénario de démo.

## 6. Précédence des variables (utile pour déboguer)

Du moins prioritaire au plus prioritaire (extrait) : `defaults/main.yml` du rôle → `group_vars/all.yml` → variables d'hôte → `set_fact` → `-e` en ligne de commande. Ici, `k8s_rpm_repo` (défaut du rôle `common`) utilise `k8s_version` (de `group_vars`) : ça fonctionne car les variables sont évaluées paresseusement, au moment de l'utilisation.

## 7. Commandes Ansible utiles

```bash
cd ansible
ansible k8s -m ping                          # joignabilité (ping Ansible, pas ICMP)
ansible k8s -m setup -a 'filter=ansible_default_ipv4'   # voir node_ip de chaque nœud
ansible-inventory --graph                    # arbre de l'inventaire
ansible-playbook playbooks/site.yml --syntax-check
ansible-playbook playbooks/site.yml --check  # simulation (limitée pour command/shell)
ansible-playbook playbooks/site.yml -l k8s       # limiter les hôtes (attention : voir ci-dessous)
ansible-playbook playbooks/site.yml --tags efs   # seulement le play EFS
ansible-playbook playbooks/site.yml -vvv     # sortie très détaillée
```

⚠ **Ne pas limiter à `workers` seul** avec `-l workers` : le rôle `worker` lit `hostvars['kube-1'].kubeadm_join_command`, un fait créé *pendant le même run* par le rôle `control_plane`. Si `kube-1` est exclu du run, la variable n'existe pas et le play échoue (`'dict object' has no attribute 'kubeadm_join_command'`). Pour ajouter un worker plus tard, il faut inclure `kube-1` (par ex. `-l control_plane,kube-4`) ou générer la commande de join à la main avec `kubeadm token create --print-join-command`.
