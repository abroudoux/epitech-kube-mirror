# 06 — Les rôles sous le capot

Pour chaque rôle : le code, puis **ce qui se passe réellement sur la machine**. Statut global : **écrit, non exécuté sur les nœuds** (syntaxe validée, template kubeadm rendu et lu comme YAML).

## Vue d'ensemble : `playbooks/site.yml`

```yaml
- name: Préparation commune des nœuds
  hosts: k8s
  roles: [common]

- name: Initialisation du control plane
  hosts: control_plane
  roles: [control_plane]

- name: Jointure des workers
  hosts: workers
  roles: [worker]

- name: CNI
  hosts: control_plane
  roles: [cni]

- name: Stockage EFS
  hosts: k8s
  roles: [efs]
  tags: [efs]

- import_playbook: verify.yml
```

Ordre et dépendances :

```
common (3 nœuds)  →  control_plane (kube-1)  →  worker (kube-2, kube-3)  →  cni (kube-1)  →  efs (3 nœuds)  →  verify
   prérequis             kubeadm init             kubeadm join               Calico              NFS            Ready ?
```

Pourquoi le CNI vient **après** la jointure des workers : le CNI se déploie par `kubectl apply` ; il n'a pas besoin que les workers soient là pour être appliqué, mais les nœuds ne passent `Ready` qu'une fois le CNI en place. On joint donc d'abord (les nœuds sont `NotReady`), puis on installe le CNI, puis `verify.yml` attend `Ready`.

`import_playbook: verify.yml` est une importation *statique* : le fichier est inclus à l'analyse, donc le `--syntax-check` de `site.yml` valide aussi `verify.yml`.

---

## Rôle `common` — préparer chaque nœud (3 nœuds)

Fichier : `roles/common/tasks/main.yml` (+ `defaults`, `handlers`).

### 1. Swap

```yaml
- name: Désactiver le swap
  ansible.builtin.command: swapoff -a
  when: ansible_swaptotal_mb > 0

- name: Retirer le swap de fstab
  ansible.builtin.replace:
    path: /etc/fstab
    regexp: '^([^#].*\sswap\s.*)$'
    replace: '# \1'
```

**Pourquoi** : kubelet refuse de démarrer si le swap est actif (par défaut) parce que le scheduler et les `limits` mémoire supposent que la RAM est la seule mémoire. **Comment** : `swapoff -a` désactive immédiatement (seulement si le fait `ansible_swaptotal_mb` indique du swap : condition `when` → idempotent) ; le `replace` commente toute ligne de `/etc/fstab` contenant `swap`, pour qu'il ne revienne pas au reboot. Sur Amazon Linux 2023 il n'y a normalement pas de swap : ces tâches sont des garde-fous.

### 2. Modules noyau

```yaml
- community.general.modprobe:
    name: "{{ item }}"
    persistent: present
  loop: [overlay, br_netfilter]
```

- `overlay` : système de fichiers en couches utilisé par containerd pour les images/conteneurs (OverlayFS).
- `br_netfilter` : permet au pare-feu (netfilter/iptables) de voir le trafic qui traverse un *bridge* Linux — nécessaire pour que les règles de `kube-proxy` s'appliquent au trafic entre pods d'un même nœud.
- `persistent: present` écrit un fichier dans `/etc/modules-load.d/` : les modules sont rechargés à chaque démarrage. Sans cela, après le redémarrage nocturne le cluster serait cassé.

### 3. Paramètres sysctl

```yaml
- ansible.posix.sysctl:
    name: "{{ item }}"
    value: "1"
    sysctl_file: /etc/sysctl.d/99-kubernetes.conf
    reload: true
  loop:
    - net.bridge.bridge-nf-call-iptables
    - net.bridge.bridge-nf-call-ip6tables
    - net.ipv4.ip_forward
```

| Paramètre | Effet |
| --- | --- |
| `net.bridge.bridge-nf-call-iptables = 1` | Le trafic IPv4 des bridges passe par iptables (requis par kube-proxy et Calico) |
| `net.bridge.bridge-nf-call-ip6tables = 1` | Idem IPv6 |
| `net.ipv4.ip_forward = 1` | Le nœud route les paquets entre interfaces (un nœud doit acheminer le trafic des pods) |

Ces paramètres sont aussi des **prérequis vérifiés par `kubeadm init`** (preflight). Les écrire dans `/etc/sysctl.d/` les rend persistants. Ces clés `net.bridge.*` n'existent qu'une fois `br_netfilter` chargé : l'ordre des tâches (modules puis sysctl) compte.

### 4. Paquets

```yaml
- ansible.builtin.dnf:
    name: [containerd, iproute-tc, conntrack-tools, socat, nfs-utils, git, iptables-nft]
    state: present
```

| Paquet | Pourquoi |
| --- | --- |
| `containerd` | Runtime de conteneurs (celui que kubelet pilote via CRI) |
| `iproute-tc` | Fournit la commande `tc` ; kubeadm vérifie sa présence en preflight |
| `conntrack-tools` | Suivi de connexions (`conntrack`), requis par kube-proxy/kubeadm |
| `socat` | Utilisé par `kubectl port-forward` |
| `nfs-utils` | Client NFS : indispensable pour monter l'EFS (`mount.nfs4`) |
| `git` | Pour cloner le dépôt sur kube-1 (utile sur tous par uniformité) |
| `iptables-nft` | Commande `iptables` (backend nftables) : utilisée par `destroy.yml` et utile au diagnostic |

### 5. Dépôt Kubernetes et paquets

```yaml
- ansible.builtin.copy:
    dest: /etc/yum.repos.d/kubernetes.repo
    content: |
      [kubernetes]
      name=Kubernetes
      baseurl={{ k8s_rpm_repo }}
      enabled=1
      gpgcheck=1
      gpgkey={{ k8s_rpm_repo }}repodata/repomd.xml.key
      exclude=kubelet kubeadm kubectl cri-tools kubernetes-cni

- ansible.builtin.dnf:
    name: [kubelet, kubeadm, kubectl]
    state: present
    disable_excludes: kubernetes
```

- `baseurl` = `https://pkgs.k8s.io/core:/stable:/v1.31/rpm/` : dépôt officiel, **une branche mineure par dépôt**. Choisir `v1.31` fixe la branche : on ne changera de mineure que volontairement.
- `gpgcheck=1` : vérifie la signature des paquets avec la clé du dépôt.
- `exclude=kubelet kubeadm kubectl ...` : protège contre une mise à jour accidentelle (`dnf update` ne les touchera pas). C'est la pratique recommandée par Kubernetes (équivalent du `apt-mark hold`). Pour installer malgré l'exclusion, la tâche passe `disable_excludes: kubernetes` (ce paramètre vient de la section du dépôt).
- Pas de version exacte épinglée : on installe le dernier patch 1.31.x **disponible au moment de l'exécution**. Conséquence : un cluster reconstruit plus tard pourrait avoir un patch plus récent, et les trois nœuds installés au même run auront la même version. Pour un épinglage strict, remplacer `kubelet` par `kubelet-1.31.X` (à envisager avant la démo).

Les trois paquets :
- `kubelet` : agent de nœud (service systemd).
- `kubeadm` : outil d'amorçage du cluster.
- `kubectl` : client en ligne de commande.
(`cri-tools` et `kubernetes-cni` sont installés comme dépendances.)

### 6. containerd

```yaml
- ansible.builtin.shell: containerd config default > /etc/containerd/config.toml
  args:
    creates: /etc/containerd/config.toml

- ansible.builtin.replace:
    path: /etc/containerd/config.toml
    regexp: 'SystemdCgroup = false'
    replace: 'SystemdCgroup = true'
  notify: restart containerd
```

- Génère la config complète par défaut (une seule fois, grâce à `creates`).
- **`SystemdCgroup = true`** : indique à runc de gérer les cgroups via systemd. kubelet utilise le driver de cgroups `systemd` (défaut de kubeadm récent) ; **les deux doivent être identiques**, sinon les pods sont instables (kubelet et runtime se disputent la gestion des cgroups). C'est l'erreur de configuration la plus classique.
- `notify: restart containerd` : si le remplacement a modifié le fichier (`changed`), le handler redémarre containerd **à la fin du play**.
- ⚠ Subtilité : les handlers s'exécutent à la fin du *play* `common`, donc avant le play `control_plane` (ils sont dans des plays distincts) : containerd est bien redémarré avant `kubeadm init`.

### 7. kubelet

```yaml
- ansible.builtin.copy:
    dest: /etc/sysconfig/kubelet
    content: "KUBELET_EXTRA_ARGS=--node-ip={{ node_ip }}\n"

- ansible.builtin.systemd: {name: containerd, enabled: true, state: started}
- ansible.builtin.systemd: {name: kubelet, enabled: true}
```

- Le paquet RPM de kubelet livre une unité systemd qui lit `EnvironmentFile=-/etc/sysconfig/kubelet` et ajoute `$KUBELET_EXTRA_ARGS` à la ligne de commande. On y met `--node-ip=<IP privée>` : **kubelet annonce l'IP privée** comme adresse du nœud (sinon il pourrait choisir une autre interface ou, pour `kube-1`, l'IP publique associée). C'est la réponse au critère « aucun lien interne ne dépend d'une IP publique ».
- `containerd` : `enabled` (démarre au boot) et `started` (démarre maintenant).
- `kubelet` : seulement `enabled`, **sans `started`** : avant `kubeadm init`/`join` il n'a pas de configuration et redémarre en boucle (normal). kubeadm le démarre au bon moment. Une version précédente du code démarrait kubelet et ignorait l'échec ; elle a été remplacée par cette forme plus propre.

---

## Rôle `control_plane` — `kubeadm init` sur kube-1

### Le template `kubeadm-config.yml.j2`

Rendu (sans OIDC), avec `node_ip=10.0.0.56` :

```yaml
apiVersion: kubeadm.k8s.io/v1beta4
kind: InitConfiguration
localAPIEndpoint:
  advertiseAddress: 10.0.0.56
nodeRegistration:
  taints: []
  kubeletExtraArgs:
    - name: node-ip
      value: "10.0.0.56"
---
apiVersion: kubeadm.k8s.io/v1beta4
kind: ClusterConfiguration
clusterName: kube
networking:
  podSubnet: 10.244.0.0/16
  serviceSubnet: 10.96.0.0/12
apiServer:
  certSANs:
    - 10.0.0.56
    - 51.21.34.129
    - 51-21-34-129.sslip.io
  extraArgs:
    - name: service-node-port-range
      value: "80-32767"
```

Deux documents YAML (séparés par `---`) : la config **d'initialisation du nœud** (`InitConfiguration`) et celle **du cluster** (`ClusterConfiguration`). Format `v1beta4` : celui de kubeadm 1.31 ; dans ce format les `extraArgs` sont une **liste de paires nom/valeur** (et non plus une map comme en v1beta3).

| Champ | Rôle |
| --- | --- |
| `localAPIEndpoint.advertiseAddress` | IP sur laquelle l'apiserver s'annonce aux autres membres : IP privée |
| `nodeRegistration.taints: []` | **Pas de taint** sur kube-1. Par défaut kubeadm met `node-role.kubernetes.io/control-plane:NoSchedule` sur le control plane (aucun pod applicatif n'y est planifié). Le sujet exige que kube-1 soit aussi worker : on déclare une liste vide (différent de « absent », qui garderait le taint par défaut) |
| `nodeRegistration.kubeletExtraArgs` | Arguments passés à kubelet de ce nœud : `node-ip` (redondant avec `/etc/sysconfig/kubelet`, mais explicite) |
| `networking.podSubnet` | CIDR des pods. kubeadm l'applique au controller-manager (`--cluster-cidr`, allocation d'un sous-bloc par nœud) |
| `networking.serviceSubnet` | CIDR des Services (ClusterIP) |
| `apiServer.certSANs` | Noms/IP **additionnels** inclus dans le certificat serveur de l'apiserver. Sans eux, un client qui joint l'API via `51.21.34.129` ou le nom sslip.io verrait une erreur TLS (« certificate valid for ... not ... »). Utile pour accéder à l'API par le domaine public plus tard |
| `extraArgs: service-node-port-range` | Argument `--service-node-port-range=80-32767` de `kube-apiserver` : autorise des NodePort aux ports 80 et 443 (ADR 0002) |

Bloc conditionnel (si `oidc_enabled`), ajoute à `extraArgs` :

| Argument apiserver | Valeur | Effet |
| --- | --- | --- |
| `oidc-issuer-url` | `https://dex.51-21-34-129.sslip.io` | L'apiserver fait confiance aux jetons signés par cet émetteur (il lit `/.well-known/openid-configuration` et les clés publiques JWKS) |
| `oidc-client-id` | `kubernetes` | Le jeton doit avoir cette audience (`aud`) |
| `oidc-username-claim` | `email` | Le nom d'utilisateur Kubernetes = le claim `email` du jeton |
| `oidc-groups-claim` | `groups` | Les groupes Kubernetes = le claim `groups` (sert au RBAC, chap. 17) |

Cas non couvert : `--oidc-ca-file`. Let's Encrypt étant publiquement reconnu, il n'est pas nécessaire tant que Dex utilise un certificat Let's Encrypt.

⚠ **Limite** : si OIDC est activé à l'init alors que Dex n'existe pas encore, l'apiserver démarre quand même (la découverte OIDC est faite paresseusement) mais l'authentification OIDC échouera jusqu'à ce que Dex réponde.

### Les tâches

```yaml
- name: Config kubeadm
  ansible.builtin.template: {src: kubeadm-config.yml.j2, dest: /etc/kubernetes/kubeadm-config.yml, mode: "0644"}
```
`template` rend le Jinja2 localement avec les variables de l'hôte et dépose le résultat. Idempotent (compare le contenu). Le dossier `/etc/kubernetes` existe déjà (créé par le paquet kubeadm/kubelet).

```yaml
- name: kubeadm init (idempotent)
  ansible.builtin.command: kubeadm init --config /etc/kubernetes/kubeadm-config.yml
  args:
    creates: /etc/kubernetes/admin.conf
```
`kubeadm init` n'est pas idempotent en soi (il échoue si le cluster existe). `creates: /etc/kubernetes/admin.conf` : si ce fichier existe, la tâche est ignorée (`ok`).

⚠ **Piège** : `admin.conf` est créé *au milieu* de `kubeadm init` (phase `kubeconfig`). Si `init` échoue après cette phase, un nouveau `site.yml` **sautera** l'init alors que le cluster est à moitié construit. Remède : `destroy.yml` avant de rejouer après un échec.

```yaml
- ansible.builtin.file: {path: "/home/ec2-user/.kube", state: directory, owner: ec2-user, mode: "0755"}
- ansible.builtin.copy: {src: /etc/kubernetes/admin.conf, dest: /home/ec2-user/.kube/config, remote_src: true, owner: ec2-user, mode: "0600"}
```
Donne à `ec2-user` un `kubectl` fonctionnel sur kube-1 : `~/.kube/config` est le fichier lu par défaut par kubectl. `remote_src: true` : la source est sur la machine cible (et non sur le contrôleur). `0600` : le fichier contient des identifiants administrateur (certificat client) — lisible uniquement par `ec2-user`. Il donne les droits `cluster-admin` : à ne pas laisser traîner (cf. chap. 15 : compte de secours).

```yaml
- ansible.builtin.command: kubeadm token create --print-join-command
  register: join_command
  changed_when: false

- ansible.builtin.set_fact:
    kubeadm_join_command: "{{ join_command.stdout }}"
```
Crée un **jeton de bootstrap** (valable 24 h par défaut) et imprime la commande complète :
`kubeadm join 10.0.0.56:6443 --token abcdef.0123456789abcdef --discovery-token-ca-cert-hash sha256:<hash>`.
`register` capture la sortie ; `set_fact` en fait une variable de l'hôte `kube-1`, lisible par les autres plays via `hostvars['kube-1']`. `changed_when: false` : créer un jeton ne compte pas comme un changement d'état à signaler. Cette commande est ré-exécutée à chaque run (nouveau jeton à chaque fois) — sans conséquence, les anciens expirent.

### Ce que fait `kubeadm init` (sous le capot)

Phases principales, dans l'ordre :

1. **preflight** : vérifie root, swap désactivé, ports libres (6443, 10250...), modules et sysctl, runtime détecté (containerd), `tc`, `conntrack`...
2. **certs** : génère l'autorité de certification du cluster (`/etc/kubernetes/pki/ca.crt`, `ca.key`), le certificat serveur de l'apiserver (avec nos SAN), les certificats clients (kubelet → apiserver, etc.), les clés de signature des comptes de service, la CA d'etcd.
3. **kubeconfig** : écrit `admin.conf`, `kubelet.conf`, `controller-manager.conf`, `scheduler.conf` dans `/etc/kubernetes/`.
4. **etcd / control-plane** : écrit les **manifestes de pods statiques** dans `/etc/kubernetes/manifests/` : `etcd.yaml`, `kube-apiserver.yaml`, `kube-controller-manager.yaml`, `kube-scheduler.yaml`. Les pods statiques sont lancés directement par **kubelet** (qui surveille ce dossier), sans passer par l'apiserver : c'est ce qui permet d'amorcer un cluster qui n'existe pas encore.
5. **kubelet-start** : écrit `/var/lib/kubelet/config.yaml` et démarre kubelet.
6. **wait-control-plane** : attend que l'apiserver réponde (jusqu'à 4 minutes).
7. **upload-config** : stocke la configuration du cluster dans un ConfigMap `kubeadm-config` (namespace `kube-system`).
8. **mark-control-plane** : pose le label `node-role.kubernetes.io/control-plane` et les taints (ici aucun).
9. **bootstrap-token** : crée le premier jeton et les règles RBAC permettant aux nœuds de rejoindre (CSR auto-approuvées).
10. **addon** : déploie **CoreDNS** (DNS interne du cluster) et **kube-proxy** (DaemonSet : règles de routage des Services).

Après l'init, `kubectl get nodes` montre `kube-1` en `NotReady` : il manque le CNI. CoreDNS reste `Pending` pour la même raison.

**Architecture résultante sur kube-1** : kubelet (systemd) → containerd → 4 pods statiques (etcd, apiserver, controller-manager, scheduler) ; etcd stocke tout l'état du cluster dans `/var/lib/etcd`.

---

## Rôle `worker` — `kubeadm join`

```yaml
- ansible.builtin.command: "{{ hostvars['kube-1'].kubeadm_join_command }}"
  args:
    creates: /etc/kubernetes/kubelet.conf
```

Exécute la commande de join mémorisée. Idempotence : `kubelet.conf` n'existe sur un worker qu'après une jointure réussie.

### Ce que fait `kubeadm join`
1. **Découverte** : le worker contacte `https://10.0.0.56:6443` avec le jeton. Il vérifie l'identité de l'apiserver en comparant l'empreinte de sa CA avec `--discovery-token-ca-cert-hash` (protège d'un faux apiserver).
2. **TLS bootstrap** : avec le jeton (droits très limités), le kubelet soumet une **CertificateSigningRequest** ; le controller-manager l'approuve et la signe automatiquement ; kubelet reçoit son certificat client définitif.
3. Écrit `/etc/kubernetes/kubelet.conf` et la config kubelet, démarre kubelet, qui enregistre le nœud auprès de l'apiserver.
4. kube-proxy (DaemonSet) est alors planifié sur ce nœud automatiquement.

Le worker se connecte à l'IP **privée** `10.0.0.56` de kube-1 (`advertiseAddress`), jamais à son IP publique.

---

## Rôle `cni` — Calico (réseau des pods)

### Pourquoi un CNI
Kubernetes exige que tout pod puisse joindre tout autre pod **sans NAT**, y compris sur un autre nœud. Kubernetes ne le fournit pas lui-même : il délègue à un **plugin CNI**. Tant qu'il n'y en a pas, les nœuds restent `NotReady` et CoreDNS `Pending`.

### Pourquoi Calico
- supporte les **NetworkPolicy** (bonus du sujet) ; Flannel de base ne les supporte pas ;
- gère l'encapsulation entre nœuds (VXLAN) sans configuration BGP ;
- fonctionne sur arm64.

### Les tâches
1. `get_url` ×2 : télécharge `tigera-operator.yaml` et `custom-resources.yaml` de la version `v3.28.2` (variable `calico_version`) depuis GitHub. Nécessite un accès Internet sur kube-1.
2. `replace` : dans `custom-resources.yaml`, remplace `cidr: 192.168.0.0/16` (valeur par défaut de Calico) par `10.244.0.0/16`. **Ce CIDR doit être identique à `podSubnet` de kubeadm**.
3. `kubectl apply --server-side --force-conflicts -f tigera-operator.yaml` : installe l'**opérateur Tigera** et les CRDs de Calico. `--server-side` est nécessaire car certaines CRDs dépassent la limite d'annotation de l'« apply » côté client (262144 octets).
4. `kubectl wait --for=condition=Established crd/installations.operator.tigera.io --timeout=120s` : attend que la CRD `Installation` soit enregistrée par l'apiserver. Sans cela, la tâche suivante peut échouer avec « no matches for kind Installation ».
5. `kubectl apply -f calico-custom-resources.yaml` : crée la ressource `Installation` (et `APIServer`) ; l'opérateur déploie alors Calico (DaemonSet `calico-node`, `calico-kube-controllers`, `calico-typha`...) dans les namespaces `calico-system` et `tigera-operator`.

`environment: {KUBECONFIG: /etc/kubernetes/admin.conf}` : les commandes `kubectl` s'exécutent en root (become) ; root n'a pas de `~/.kube/config`, on lui indique donc explicitement le fichier admin.

`changed_when: true` sur les `apply` : `kubectl apply` ne dit pas clairement s'il a modifié quelque chose en sortie brute ; on le marque toujours comme changé (honnête mais bruyant). Les téléchargements `get_url` sont, eux, idempotents.

### Comportement réseau obtenu
Dans `custom-resources.yaml` de Calico 3.28 : pool d'adresses `10.244.0.0/16`, `blockSize: 26` (chaque nœud reçoit un bloc de 64 adresses), `encapsulation: VXLANCrossSubnet`, `natOutgoing: Enabled`. VXLAN encapsule le trafic entre nœuds dans de l'UDP port 4789 : **autorisé** ici par la règle « tout depuis le groupe » du security group. `natOutgoing` masque les pods derrière l'IP du nœud pour sortir sur Internet (nécessaire pour tirer des images). *(Valeurs par défaut du manifeste Calico 3.28 à ma connaissance ; à confirmer en lisant le fichier téléchargé.)*

---

## Rôle `efs` — montage NFS de l'EFS

```yaml
- ansible.builtin.assert:
    that: efs_dns | length > 0
    fail_msg: "Renseigner efs_dns dans group_vars/all.yml ..."

- ansible.builtin.file: {path: "{{ efs_mount_point }}", state: directory, mode: "0755"}

- ansible.posix.mount:
    src: "{{ efs_dns }}:/"
    path: "{{ efs_mount_point }}"
    fstype: nfs4
    opts: nfsvers=4.1,rsize=1048576,wsize=1048576,hard,timeo=600,retrans=2,noresvport,_netdev
    state: mounted
```

- `assert` : échoue tôt et clairement si `efs_dns` est vide, plutôt que de planter dans `mount`.
- `mount state: mounted` : (1) ajoute la ligne dans `/etc/fstab` (persistance), (2) monte maintenant si ce n'est pas déjà fait. Idempotent.
- Options NFS (reprises des recommandations AWS pour EFS) :

| Option | Sens |
| --- | --- |
| `nfsvers=4.1` | Version NFS recommandée par AWS pour EFS |
| `rsize/wsize=1048576` | Blocs de lecture/écriture de 1 Mio (débit) |
| `hard` | Les appels bloquent et retentent si le serveur ne répond pas (évite la corruption silencieuse) |
| `timeo=600` | Délai de 60 s (en dixièmes de seconde) avant retransmission |
| `retrans=2` | Nombre de retransmissions |
| `noresvport` | Utilise un nouveau port source après reconnexion (évite des blocages après coupure réseau) |
| `_netdev` | Marque le montage comme dépendant du réseau : montage après le réseau au boot |

- Joue sur `k8s` (les 3 nœuds), avec le tag `efs` : `ansible-playbook site.yml --tags efs` pour ne rejouer que cela.

⚠ **Limites** : non testé ; on utilise le client NFS standard et pas `amazon-efs-utils` (chiffrement en transit TLS non activé) ; dépend du *mount target* et de son security group. **Ce montage ne fait pas encore de l'EFS un stockage Kubernetes** : il faudra, au Jalon 7, déclarer un PV (NFS statique) ou installer le driver CSI (cf. chapitre 06 des cours).

---

## Playbook `verify.yml` — preuve que le cluster est sain

```yaml
- hosts: control_plane
  environment: { KUBECONFIG: /etc/kubernetes/admin.conf }
  tasks:
    - kubectl wait --for=condition=Ready node --all --timeout=300s
    - kubectl get nodes -o wide        → register nodes
    - kubectl get pods -A              → register pods
    - debug: msg="{{ nodes.stdout_lines + [''] + pods.stdout_lines }}"
```

`kubectl wait ... Ready` **bloque jusqu'à 5 minutes** puis échoue : le play échoue donc si un nœud n'est pas `Ready`. C'est le critère « les 3 nœuds sont Ready » du cadrage. `nodes.stdout_lines + [''] + pods.stdout_lines` concatène deux listes de lignes avec une ligne vide au milieu pour un affichage lisible.

Limite : `--all` attend les nœuds *déjà enregistrés* ; si un worker n'a pas rejoint, il n'est pas dans la liste et `verify` ne le détecte pas. Un contrôle `3 nœuds` explicite pourrait être ajouté.

---

## Playbook `destroy.yml` — repartir de zéro

```yaml
- hosts: k8s
  tasks:
    - ansible.builtin.command: kubeadm reset -f
      failed_when: false
    - ansible.builtin.shell: |
        rm -rf /etc/cni/net.d /var/lib/cni /etc/kubernetes /var/lib/etcd $HOME/.kube
        iptables -F && iptables -t nat -F && iptables -t mangle -F && iptables -X
      changed_when: true
```

- `kubeadm reset -f` : arrête kubelet, supprime les pods statiques, les certificats, les données etcd, le kubeconfig du nœud. `-f` : sans confirmation. `failed_when: false` : ne pas échouer si le nœud n'a jamais été initialisé.
- Le `shell` supprime les restes que `kubeadm reset` ne nettoie pas (config CNI `/etc/cni/net.d`, état CNI, dossier `.kube`) puis **vide les règles iptables** : filter, nat, mangle (`-F` vide les chaînes, `-X` supprime les chaînes utilisateur). Les anciennes règles de kube-proxy/Calico, laissées en place, perturberaient le nouveau cluster.
- ⚠ Sous `become` (root via sudo), `$HOME` peut valoir `/root` ou celui de `ec2-user` selon la configuration sudo : le `~/.kube/config` d'`ec2-user` n'est pas forcément supprimé. Sans conséquence grave : `site.yml` le réécrit.
- ⚠ Ne supprime pas : les paquets, `/etc/containerd`, la config sysctl/modules, le montage EFS, la clé SSH. C'est volontaire : `site.yml` rejoué est idempotent sur ces parties. Il ne **vide pas non plus les interfaces réseau virtuelles** (`cni0`, `vxlan.calico`, `tunl0`) : un redémarrage du nœud ou `ip link delete` les supprime.
- Sur `kube-1`, ce playbook efface aussi `/etc/kubernetes` du contrôleur lui-même : il s'exécute en `local`, donc ne se coupe pas (la clé SSH et le dépôt sont ailleurs).
