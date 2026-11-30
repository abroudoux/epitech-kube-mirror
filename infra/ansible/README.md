# Ansible : installation du cluster

Ce dossier installe le cluster Kubernetes (kubeadm) sur `kube-1`, `kube-2`, `kube-3`.
Il grandit à chaque commit. À la fin, ce fichier décrit toute la structure.

## Les dossiers

| Dossier | Rôle | Question à laquelle il répond |
|---|---|---|
| `inventories/` | La liste des machines et la façon de s'y connecter | **Où** et **comment** me connecter ? |
| `roles/` | Une brique réutilisable par sujet (containerd, kubeadm, Calico...) | **Comment** installer cette brique ? |
| `playbooks/` | Les playbooks : les points d'entrée qu'on lance (voir ci-dessous) | **Quelles briques, sur quelles machines, dans quel ordre** ? |
| `playbooks/group_vars/`, `playbooks/host_vars/` | Les valeurs de configuration (versions, plages réseau, secrets chiffrés) | **Avec quelles valeurs** ? |
| `ansible.cfg` | Réglages d'Ansible pour ce projet | |

Dans `playbooks/` :

```
playbooks/
├── site.yml                  installation complète : enchaîne les 6 phases + verify (task install)
├── verify.yml                contrôle l'état réel du cluster
├── reset.yml                 DÉTRUIT le cluster (task reset), volontairement hors de site.yml
├── bootstrap.yml             prépare kube-1 comme machine de contrôle (task sync)
├── launch.yml                lance un playbook dans tmux sur kube-1, depuis le Mac
├── 1_prepare_nodes.yml       phase 1 : OS, containerd, paquets, kubelet
├── 2_init_control_plane.yml  phase 2 : kubeadm init sur kube-1
├── 3_join_workers.yml        phase 3 : kube-2 et kube-3 rejoignent
├── 4_install_cni.yml         phase 4 : Calico
├── 5_ingress.yml             phase 5 : Traefik + cert-manager (entrée HTTP/HTTPS sur 80/443)
├── 6_headlamp.yml            phase 6 : Headlamp (dashboard d'administration, jalon 4)
├── group_vars/  host_vars/   variables
```

> `group_vars/` et `host_vars/` sont à côté des playbooks : Ansible ne les charge qu'à côté
> de l'inventaire ou du playbook lancé (donc tous les playbooks sont à plat dans `playbooks/`,
> sans sous-dossier). Ainsi une seule copie des variables sert aux deux inventaires.
> Toutes les commandes se lancent depuis `infra/ansible/` : `ansible-playbook -i inventories/ssh playbooks/verify.yml`.

## Le principe

```
playbook  =  sur quel groupe de machines  +  quels rôles, dans quel ordre
rôle      =  les tâches pour installer une brique
inventaire = les machines et la connexion  (seule chose qui change entre un run
             depuis le Mac par SSM et un run depuis kube-1 par SSH)
```

## Les inventaires

Deux inventaires, **mêmes groupes**, connexion différente :

```
inventories/
├── ssm/   depuis le Mac      ansible_connection: aws_ssm, ansible_host = ID d'instance
└── ssh/   depuis kube-1      ansible_connection: ssh,     ansible_host = IP privée
```

Groupes : `control_plane` (kube-1, fait le `kubeadm init`), `workers` (kube-2 et kube-3,
font le `kubeadm join`), `k8s_cluster` (les deux ensemble).

Pas d'inventaire par défaut dans `ansible.cfg` : on écrit toujours `-i inventories/ssm`
ou `-i inventories/ssh`, pour ne pas lancer un run avec la mauvaise connexion.

Vérifier un inventaire : `ansible-inventory -i inventories/ssm --graph`

## Les variables et le vault

```
playbooks/group_vars/all/main.yml    valeurs publiques (version, plages réseau, ports, kubelet)
playbooks/group_vars/all/vault.yml   secrets, CHIFFRÉ avec ansible-vault
playbooks/host_vars/<machine>.yml    valeurs propres à une machine (node_ip = IP privée)
.vault_pass                mot de passe du vault : local, JAMAIS dans Git
```

- `playbooks/group_vars/all/` est un dossier : tous ses fichiers sont lus.
- Le mot de passe du vault se partage entre nous **hors Git**. Sans `.vault_pass`
  dans ce dossier, Ansible ne peut pas lire les secrets.
- `node_ip` est l'IP privée de chaque machine, identique quelle que soit la connexion.
  L'adresse de l'API en est déduite (`ansible_host` vaut un ID d'instance en SSM).
- Voir un secret : `ansible-vault view playbooks/group_vars/all/vault.yml`
  Le modifier : `ansible-vault edit playbooks/group_vars/all/vault.yml`
- Le token du `kubeadm join` n'est stocké nulle part : il est généré pendant le run.

## Le bootstrap (`playbooks/bootstrap.yml`)

Rend kube-1 capable de lancer Ansible sur tout le cluster en SSH. À lancer depuis le Mac,
par SSM (le SSH n'existe pas encore). Compter quelques minutes (SSM : ~5 à 60 s par tâche).

```bash
export OBJC_DISABLE_INITIALIZE_FORK_SAFETY=YES   # nécessaire sur macOS pour aws_ssm
export AWS_PROFILE=kubequest                     # après : task login
ansible-playbook -i inventories/ssm playbooks/bootstrap.yml
```

- Play 1 (`control_plane`, rôle `ansible_control_node`) : installe git, tmux, Python 3.12,
  un venv `~/ansible-venv` avec ansible-core, génère la clé SSH, envoie le projet (archive)
  et le `.vault_pass`, installe les collections de `requirements.yml`.
- Play 2 (`k8s_cluster`) : dépose la clé publique de kube-1 dans `authorized_keys` de
  **toutes** les machines, kube-1 compris (l'inventaire `ssh` joint aussi kube-1 par SSH).
- Rejouable sans risque : relancé, il ne change que ce qui diffère (idempotence).
- `--check` s'arrête sur une machine vierge (le dossier à remplir n'existe que dans un vrai run).
- Vérifier ensuite depuis kube-1 :
  `cd ~/ansible && ~/ansible-venv/bin/ansible -i inventories/ssh k8s_cluster -m ping`

## Démarrer les VMs AWS (`task start`)

Les 3 machines sont éteintes chaque soir. Avant tout le reste :

```bash
task login     # si la session AWS a expiré
task start     # démarre kube-1, kube-2 et kube-3, attend qu'elles soient prêtes (2-3 min)
task status    # état et IP publique des 3 machines
```

Les IP publiques de kube-2 et kube-3 changent à chaque démarrage (celle de kube-1 est stable),
mais cela ne gêne pas : Ansible passe par les IDs d'instance (SSM) et les IP privées.

## Envoyer le code sur kube-1 (`task sync`)

On écrit le code sur le Mac, mais on lance l'installation depuis kube-1 : il faut donc
**renvoyer le code à chaque modification**, avant de lancer une phase.

```bash
task sync        # depuis la racine du dépôt, ~1 à 3 min (SSM)
```

- C'est `playbooks/bootstrap.yml --tags sync` : seules les tâches d'envoi sont jouées (archive,
  décompression, `.vault_pass`, collections).
- L'archive contient le dossier de travail **tel quel** (même non committé). Le fichier
  `~/ansible/SYNCED_FROM.txt` sur kube-1 indique le commit, le nombre de fichiers non
  committés, l'auteur et l'heure du dernier envoi. kube-1 est partagé : le dernier qui
  synchronise écrase les autres, d'où ce fichier.
- Pas de `git pull` sur kube-1 : le dépôt est privé et nous ne pouvons pas y ajouter de
  clé de déploiement (droits administrateur nécessaires).

## Phase 1 : préparer les nœuds (`playbooks/1_prepare_nodes.yml`)

Depuis kube-1, en SSH, après un `task sync` (le nom de la phase est le nom du playbook) :

```bash
# sur kube-1 (task connect), ou depuis le Mac avec ansible -i inventories/ssm kube-1 -m command
cd ~/ansible
~/ansible-venv/bin/ansible-playbook -i inventories/ssh playbooks/1_prepare_nodes.yml
```

Rôle `common`, sur les 3 machines : paquets (iptables-nft, conntrack, socat, tc), swap
désactivé, SELinux permissif, modules `overlay` et `br_netfilter`, paramètres réseau du noyau
(`ip_forward`...), noms `kube-1/2/3` (avec `preserve_hostname` pour que cloud-init ne les
remplace pas au redémarrage), `/etc/hosts`, chrony actif. Tout ce qui doit survivre à
l'extinction du soir est écrit dans des fichiers (`/etc/modules-load.d`, `/etc/sysctl.d`...).

Rôle `containerd` (même playbook, joué après `common`) : paquet Amazon Linux 2.2.7 verrouillé
avec `dnf versionlock` (un `dnf update` ne le change pas), config = défaut de cette version
+ `SystemdCgroup = true` + image `pause:3.10.2` (celle de kubeadm 1.36), service activé.
Le redémarrage de containerd passe par un **handler** : il ne se déclenche que si la config
a vraiment changé.

Rôle `kubernetes_packages` (3e rôle de `1_prepare_nodes.yml`) : dépôt officiel `pkgs.k8s.io` de la
version mineure (`kubernetes_minor_version`), versions figées par `exclude` dans le dépôt
(méthode officielle, levée seulement par `disable_excludes` lors d'une installation voulue),
`kubeadm` + `kubelet` + `crictl` sur les 3 nœuds, `kubectl` sur kube-1 seulement. Le kubelet est
**activé mais pas démarré** : sans config il échouerait en boucle, c'est `kubeadm init/join` qui
l'écrit puis le démarre. Pour monter en version : changer `kubernetes_minor_version` et
`kubernetes_version` dans `playbooks/group_vars/all/main.yml`, control plane d'abord, workers ensuite.

Le même rôle installe **`helm`** sur kube-1 seulement (comme `kubectl`) : il sert à installer les
charts publiés (Traefik, cert-manager...). Il n'existe pas en paquet dnf : le rôle télécharge
l'archive officielle ARM64 de `get.helm.sh`, vérifiée par sa somme SHA-256, et ne le fait que si
la version installée diffère de `helm_version`. Pour changer de version : modifier `helm_version`
**et** `helm_checksum` dans `playbooks/group_vars/all/main.yml`, puis relancer la phase 1.

Rôle `kubelet_config` (4e rôle de `1_prepare_nodes.yml`) : écrit sur chaque nœud un patch kubeadm
(`/etc/kubernetes/patches/kubeletconfiguration+merge.yaml`) avec ses réservations de ressources
(`kubeReserved`, `systemReserved`, `evictionHard`). Pourquoi un patch : kubeadm enregistre la config
du kubelet dans un ConfigMap **commun au cluster**, que les workers récupèrent en rejoignant ; sans
patch, ils hériteraient des valeurs de kube-1. Le patch lit les variables de **chaque** machine.

## Lancer l'installation depuis le Mac (`task install`)

```bash
task install                                   # site.yml : toutes les phases, dans l'ordre
task install PLAYBOOK=2_init_control_plane.yml # une seule phase
task install-log                               # fin du journal (LINES=80 pour plus)
task verify                                    # contrôle l'état du cluster et affiche le résumé
```

`task install` fait un `sync` du code, puis `playbooks/launch.yml` démarre le playbook dans une
session **tmux `cluster` sur kube-1** (en SSH, rapide) et rend la main : le run continue même
si le Mac ou la session SSM s'arrête. Le journal est `~/install.log` sur kube-1, et sa dernière
ligne donne le code de fin (`code 0` = réussi). Une seconde installation en parallèle est refusée.
Suivre en direct : `task connect` puis `tmux attach -t cluster` (quitter avec `Ctrl-b d`).
`site.yml` importe les phases (`1_prepare_nodes.yml`, `2_init_control_plane.yml`...) : chacune reste
lançable seule.

## Phase 2 : créer le cluster (`2_init_control_plane.yml`)

Rôle `control_plane`, sur kube-1 seulement. Tout passe par `kubeadm-config.yaml`, généré depuis
nos variables : adresse de l'API (`10.0.0.56:6443`), plages réseau, `certSANs`, plage NodePort
`80-32767`, **aucun taint**, patch kubelet. Deux fichiers lus par l'API, montés dans son
conteneur avec `extraVolumes` : `EncryptionConfiguration` (clé secretbox du vault, droits `0600`,
`no_log`) et `AuthenticationConfiguration` (OIDC dex, rechargé à chaud par l'API).

- `kubeadm init` n'est jouable qu'une fois : la tâche porte `creates: /etc/kubernetes/admin.conf`.
- Tag `config` : `--tags config` écrit les fichiers sans lancer `kubeadm init` ; on peut alors
  valider avec `kubeadm config validate` puis `kubeadm init --dry-run` (aucune modification).
- Vérifié après `init` : kube-1 `NotReady` (normal sans CNI), coredns `Pending`, API `/readyz` ok,
  `allocatable` = capacité - réservations, secrets chiffrés dans etcd (`k8s:enc:secretbox:v1:key1`).
- Sans dex, l'API journalise « connection refused » toutes les 10 s vers l'issuer : sans
  conséquence, l'authentification OIDC s'active seule quand dex répond.
- `oidc_client_id` est provisoire (`kubernetes`) : à fixer, identique côté dex, avant son déploiement.

## Phase 3 : les workers rejoignent (`3_join_workers.yml`)

Rôle `join_cluster`, sur kube-2 et kube-3. Le token et l'empreinte de la CA sont obtenus **sur
kube-1** avec `delegate_to`, puis passent au worker par un `JoinConfiguration` (nécessaire pour
`patches.directory` : chaque worker applique ses propres réservations kubelet). Le token n'est
jamais stocké : durée de vie 1 h, fichier de config supprimé même en cas d'échec (`block` +
`always`), token révoqué après le join. Le worker vérifie le cluster par l'empreinte de la CA
(`caCertHashes`), pas par `unsafeSkipCAVerification`. Garde d'idempotence : `kubelet.conf` existe.
Après le join les nœuds sont `NotReady` jusqu'à l'installation de Calico.

## Phase 4 : le réseau des pods (`4_install_cni.yml`)

Rôle `cni_calico`, sur kube-1 : Calico **3.33.1** (la version qui teste Kubernetes 1.36), installé
par l'opérateur Tigera : CRD, opérateur, puis une ressource `Installation` générée depuis nos
variables (`pod_cidr`, `calico_encapsulation`). Trois points à retenir :

- **VXLAN en permanence** : le mode par défaut `VXLANCrossSubnet` n'encapsule pas entre machines
  d'un même sous-réseau, et AWS (source/dest check) jetterait le trafic.
- **Seule la ressource `Installation`** est déployée : le fichier officiel ajoute APIServer, Goldmane
  et Whisker (observabilité), du gaspillage de RAM sur des machines de 4 Go.
- **Idempotence par fichier-témoin** (`/etc/kubernetes/calico/<version>/.applied`, empreinte des
  manifestes) : `kubectl apply --server-side` affiche « serverside-applied » même sans changement, et
  `kubectl diff` échoue sur un namespace pas encore créé. Rejouer ne change donc rien (`changed=0`).

Vérifié : nœuds `Ready`, plus de taint, pool `10.244.0.0/16` en VXLAN, ping 0 % de perte entre un
pod sur kube-2 et un pod sur kube-3, DNS et sortie Internet depuis un pod.

## Phase 5 : l'entrée HTTP/HTTPS (`5_ingress.yml`)

Rôle `traefik`, sur kube-1 : l'**Ingress controller** Traefik, installé avec son chart officiel par
`helm` (version figée : `traefik_chart_version` dans `playbooks/group_vars/all/main.yml`, le chart
42.4.1 installe Traefik v3.7.19). Il reçoit tout le trafic HTTP/HTTPS et l'envoie vers la bonne
application selon le nom de domaine demandé (ressources `Ingress`).

```
Navigateur ── http://<app>.51-21-34-129.sslip.io ──▶ kube-1:80 (security group AWS)
  ──▶ Service traefik (NodePort 80 / 443, décision 11) ──▶ pod Traefik (n'importe quel nœud)
  ──▶ Ingress « ce nom → ce Service » ──▶ pods de l'application
```

- Les valeurs du chart sont écrites dans `/etc/kubernetes/traefik/values.yaml` (modèle
  `roles/traefik/templates/values.yaml.j2`) : Service en **NodePort 80 et 443**, 1 réplique,
  petites ressources, Traefik **IngressClass par défaut** (un Ingress sans classe passe par lui).
  Le dashboard de Traefik n'est pas exposé.
- `helm upgrade --install --wait` n'est lancé que si les valeurs, la version du chart ou l'état de
  la release ont changé : sinon `helm upgrade` créerait une révision à chaque passage. Un deuxième
  passage affiche donc `changed=0`.
- Le rôle se termine par un `assert` sur les ports du Service (`web=80`, `websecure=443`).
- **Politique HTTP** : le port 80 redirige tout (301) vers HTTPS (redirection du point d'entrée
  `web` vers `websecure`).
- sslip.io : un nom qui contient une IP (`whoami.51-21-34-129.sslip.io`) est résolu vers cette
  IP, sans DNS à gérer. Sans application déclarée, Traefik répond **404** : c'est normal.
- Voir l'état : `helm list -A` et `kubectl -n traefik get pods,svc` (sur kube-1, en root).

Rôle `cert_manager`, sur kube-1 : **cert-manager** (chart officiel, `cert_manager_chart_version`,
v1.21.3, testée avec Kubernetes 1.33 à 1.36) obtient et renouvelle seul les certificats HTTPS
auprès de Let's Encrypt. Même méthode que Traefik pour helm ; les CRD sont installées par le chart
et **gardées** si on le désinstalle (les supprimer effacerait tous les certificats).

Le rôle crée deux **ClusterIssuers**, en validation **HTTP-01** par Traefik, sans e-mail :

| ClusterIssuer | Certificats | Quand |
|---|---|---|
| `letsencrypt-staging` | non reconnus par les navigateurs, limites larges | pour mettre au point |
| `letsencrypt-prod` | vrais certificats, limites strictes (5 identiques par semaine) | une fois que ça marche en staging |

Pour qu'une application ait un certificat, son `Ingress` porte l'annotation de l'issuer et un bloc
`tls` ; cert-manager crée le `Certificate`, passe le défi et range le certificat dans le Secret :

```yaml
metadata:
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod   # letsencrypt-staging pour tester
spec:
  tls:
    - hosts: [whoami.51-21-34-129.sslip.io]
      secretName: whoami-tls
```

Le défi HTTP-01 passe malgré la redirection vers HTTPS (Let's Encrypt la suit ; vérifié avec un
certificat staging). Voir l'état : `kubectl get clusterissuer`, `kubectl get certificate -A`.

## Phase 6 : le dashboard d'administration (`6_headlamp.yml`)

Rôle `headlamp`, sur kube-1 : **Headlamp** (chart officiel, `headlamp_chart_version` dans
`playbooks/group_vars/all/main.yml`, le chart 0.46.0 installe Headlamp v0.45.0), choisi face à
`kubernetes-dashboard` pour le jalon 4 (décision #5 du cadrage) — plus léger (~50m CPU, 64Mi RAM)
et une intégration OIDC plus directe. Même méthode que les rôles `traefik` et `cert_manager` pour
`helm` (installé/mis à jour seulement si les valeurs, la version ou l'état de la release ont
changé).

- Exposé par un `Ingress` Traefik HTTPS, comme n'importe quelle application : `headlamp.51-21-34-129.sslip.io`,
  certificat `letsencrypt-prod` (rôle `cert_manager`).
- **Pas de `cluster-admin` en dur** (valeur par défaut du chart) : le rôle lie Headlamp au
  `ClusterRole` `edit` (`headlamp_cluster_role`), en attendant un RBAC plus fin au jalon 3.
- **OIDC pas encore branché** : dex n'est pas encore déployé (jalon 3). En attendant, connexion à
  Headlamp par un jeton de `ServiceAccount` (voir ci-dessous). Le chart supporte l'OIDC natif
  (`config.oidc`) : à activer une fois dex en place, à la place du jeton.
- Le rôle se termine par un `assert` sur l'état `Ready` du déploiement.

## Phase 7 : vérifier (`playbooks/verify.yml`)

Contrôle l'état **réel** du cluster avec des `assert`, car un `ok` d'Ansible dit seulement que la
tâche a fait ce qu'on lui demandait, pas que le résultat est le bon : 3 nœuds `Ready`, aucun taint
control-plane (décision 7), aucun pod en erreur, pool Calico conforme (décisions 9 et 10), secrets
chiffrés dans etcd (secret de test créé puis supprimé, valeur brute lue avec `etcdctl`), l'entrée
HTTP/HTTPS (port 80 redirigé vers HTTPS, port 443 qui répond, ClusterIssuers Let's Encrypt prêts), et
l'expiration des certificats. Un second play contrôle l'**EFS** (décision 14) sur les 3 machines :
`/mnt/efs` est un montage NFS, et un fichier écrit depuis kube-1 est lisible depuis kube-2 et kube-3
(preuve que le stockage est partagé ; le fichier est supprimé ensuite). `--tags network` ajoute un ping entre pods de deux machines et un
test DNS. À lancer seul : **`task verify`** (depuis le Mac : lance le contrôle, attend la fin et affiche le
résumé des `assert`, ~3 min), ou depuis kube-1
`ansible-playbook -i inventories/ssh playbooks/verify.yml --tags all,network`.

## Repartir de zéro (`task reset`)

```bash
task reset      # DÉTRUIT le cluster (demande confirmation), puis :
task install    # le reconstruit entièrement
```

`playbooks/reset.yml` (rôle `cluster_reset`) remet les 3 machines dans l'état d'**avant `kubeadm init`** :
les paquets, containerd et la préparation de l'OS restent (longs à refaire). Il refuse de tourner
sans `-e confirm_reset=yes` (que `task reset` ajoute après une question). `kubeadm reset` ne fait que
le minimum : il laisse la configuration CNI (`/etc/cni/net.d`), les règles iptables de kube-proxy et
Calico, `~/.kube` (identifiants administrateur) et tout ce que nos rôles ont posé. Le rôle nettoie
tout cela, dont le **fichier-témoin de Calico** : s'il survivait, la réinstallation sauterait Calico.
`kubeadm reset` laisse aussi les dossiers `/etc/kubernetes/pki` et `/var/lib/etcd` (vides), les pods
et conteneurs arrêtés dans containerd, et des règles iptables dans **toutes** les tables (Calico
écrit jusque dans `raw`), en IPv4 comme en IPv6 : le rôle supprime tout cela aussi.
Il se termine par un `assert` qui vérifie que chaque nœud est réellement vierge (plus de
certificats, de pods, de conteneurs même arrêtés, de règles iptables `KUBE-*`/`cali-*` ni de ports
Kubernetes). Rejouable : sur un nœud vierge, rien ne change.

## Avancement

- [x] 1. Squelette
- [x] 2. Inventaires
- [x] 3. Variables et vault
- [x] 4. Bootstrap de kube-1
- [x] 5. Rôle common (préparation de l'OS)
- [x] 6. Rôle containerd
- [x] 7. Rôle kubernetes_packages
- [x] 8. Rôle kubelet_config (réservations du kubelet par nœud)
- [x] 9. Lanceur depuis le Mac (task install)
- [x] 10. Rôle control_plane (kubeadm init)
- [x] 11. Rôle join_cluster (kubeadm join des workers)
- [x] 12. Rôle cni_calico (réseau des pods)
- [x] 13. verify.yml (contrôle de l'état final)
- [x] 14. helm (rôle kubernetes_packages) et rôle traefik (Ingress sur 80/443)
- [x] 15. Rôle cert_manager (Let's Encrypt staging et prod), redirection HTTP vers HTTPS
- [x] 16. Rôle headlamp (dashboard d'administration, jalon 4)
