# 04 — AWS et réseau : les contraintes qui façonnent la solution

Tout ce qui est surprenant dans le code Ansible (exécution depuis `kube-1`, plage NodePort étendue, IP privées partout) vient de la plateforme AWS fournie. Ce document explique cette plateforme.

## 1. Le compte et l'identité

| Élément | Valeur |
| --- | --- |
| Compte AWS | `220686507842` |
| Rôle assumé | `AWSReservedSSO_kubequest2-student_3cc8bda687edbb7a` |
| Utilisateur | `arthur.broudoux@epitech.eu` |
| Profil CLI | `kubequest` |
| Portail SSO | `https://d-806767d0f5.awsapps.com/start` |
| Région du SSO (Identity Center) | `eu-west-3` (Paris) |
| Région des ressources (EC2, SSM) | `eu-north-1` (Stockholm) |

### Comment fonctionne l'authentification (IAM Identity Center)

1. `aws configure sso` enregistre un **client OIDC** auprès du service `oidc.eu-west-3.amazonaws.com` (appel `RegisterClient`) puis écrit le profil dans `~/.aws/config`.
2. `aws sso login --profile kubequest` (tâche `task login`) ouvre le navigateur : tu t'authentifies sur le portail, et le CLI reçoit un **jeton d'accès SSO** stocké dans `~/.aws/sso/cache/`.
3. À chaque commande, le CLI échange ce jeton contre des **identifiants temporaires** du rôle `kubequest2-student` (appel `sso:GetRoleCredentials`). Ils expirent (quelques heures) : d'où la tâche `task login` pour « renouveler la session ».
4. Le nom `AWSReservedSSO_...` indique un rôle créé automatiquement par Identity Center à partir d'un *permission set* (`kubequest2-student`).

C'est pourquoi la région du SSO (`eu-west-3`) peut différer de celle des ressources (`eu-north-1`) : l'Identity Center est un service global rattaché à une région, indépendant d'où vivent les instances. Dans `~/.aws/config` : `sso_region = eu-west-3` (portail) et `region = eu-north-1` (commandes EC2/SSM).

## 2. Les trois instances

| Nom AWS | Nom projet | ID | Type | Arch. | IP privée | IP publique | AZ |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `ec2-group-51-node-1` | kube-1 | `i-020d7cbfd7d0c1232` | t4g.medium | arm64 | `10.0.0.56` | `51.21.34.129` | eu-north-1a |
| `ec2-group-51-node-2` | kube-2 | `i-0f4d53ef42139ad6a` | t4g.medium | arm64 | `10.0.0.93` | aucune | eu-north-1a |
| `ec2-group-51-node-3` | kube-3 | `i-0ffe3e1672f7a85f5` | t4g.medium | arm64 | `10.0.0.203` | aucune | (non relevée) |

- Image (AMI) : `ami-046761ecc25b44798`, Amazon Linux 2023.
- `t4g` = processeurs AWS Graviton (ARM 64 bits). 2 vCPU, 4 Gio de RAM. Disques de 30 Go.
- Profil d'instance IAM : `kubequest2-group-51-ec2-profile` (permet à l'agent SSM de fonctionner).
- **L'IP publique `51.21.34.129` de `kube-1` est stable** : c'est une adresse élastique (elle apparaissait même quand l'instance était arrêtée). Les workers n'ont pas d'IP publique du tout.

### Conséquence ARM64
Chaque image de conteneur déployée doit exister en `linux/arm64` (la plupart des images officielles sont multi-arch : Traefik, Keycloak, Prometheus, ArgoCD le sont ; l'image de l'application MyEpitech est à vérifier). Les binaires téléchargés (Calico, kubeadm) sont installés en version multi-arch via leurs dépôts/manifestes.

### Cycle de vie : arrêt nocturne
Les VM sont arrêtées chaque soir. Elles ont été **démarrées pendant cette session** avec `aws ec2 start-instances`. Au redémarrage :
- les **IP privées sont conservées** (elles sont liées à l'interface réseau, pas à l'état) ;
- l'IP publique de `kube-1` (élastique) est conservée ;
- les services `containerd` et `kubelet` sont `enabled` : ils repartent seuls ;
- les montages dans `/etc/fstab` (EFS) sont réappliqués (option `_netdev`).
C'est ce qui rend la solution compatible avec le critère « survit au redémarrage ».

## 3. SSM Session Manager : ce que c'est et pourquoi il est limitant

**SSM (Systems Manager) Session Manager** permet d'ouvrir un shell sur une instance **sans port entrant ni clé SSH** : un agent (`amazon-ssm-agent`) sur l'instance ouvre une connexion **sortante** vers le service SSM. Le client (`aws ssm start-session` + `session-manager-plugin`) passe par ce service.

```
Mac ──(HTTPS, IAM)──► service SSM AWS ◄──(connexion sortante)── agent SSM sur l'instance
                         relaie le flux
```

L'agent sait fonctionner car le profil d'instance IAM lui donne les droits nécessaires et que l'instance a une sortie Internet.

### Ce que le rôle étudiant autorise ou interdit (testé)

| Action | Résultat |
| --- | --- |
| `sts get-caller-identity` | ✅ |
| `ssm describe-instance-information` | ✅ |
| `ec2 describe-instances`, `describe-security-groups` | ✅ |
| `ec2 start-instances` | ✅ |
| `ssm start-session` (shell par défaut, `task connect`) | ✅ (utilisé par la procédure) |
| `ssm send-command` | ❌ AccessDenied |
| `ssm start-session` avec `AWS-StartNonInteractiveCommand` | ❌ AccessDenied |
| `ssm start-session` avec `AWS-StartSSHSession` | ❌ AccessDenied |
| `efs describe-file-systems` | ❌ AccessDenied |

Pourquoi c'est important : un **document SSM** décrit ce que la session fait. Le document par défaut (shell interactif) est autorisé ; `AWS-StartSSHSession` (qui encapsule du SSH dans la session SSM) et `AWS-StartNonInteractiveCommand` ne le sont pas. Sans eux, **aucun outil non interactif (Ansible compris) ne peut atteindre les nœuds depuis l'extérieur**.

## 4. Le security group

`sg-0799ff1be9c7a94c7` (celui de `kube-1`) :

| Entrée | Source |
| --- | --- |
| TCP 80 | 0.0.0.0/0 (Internet) |
| TCP 443 | 0.0.0.0/0 (Internet) |
| Tout protocole | le groupe lui-même |

(La commande a affiché les règles d'entrée : deux ports publics et une règle « tout » depuis le groupe.) **Pas de port 22, pas de 6443.** Un security group est un pare-feu *stateful* : les réponses aux connexions sortantes sont autorisées automatiquement.

Conséquences concrètes :

1. **SSH uniquement interne** : les instances du groupe se parlent librement (SSH de `kube-1` vers `kube-2`, API Kubernetes 6443, kubelet 10250, VXLAN de Calico UDP 4789, NFS 2049 vers l'EFS si l'EFS est dans le même groupe...). Rien n'est joignable depuis Internet sauf 80 et 443.
2. **Seuls 80 et 443 sont exposés** : toute exposition HTTP(S) doit arriver sur ces ports de `kube-1` → NodePort 80/443 pour Traefik (ADR 0002).
3. **`kubectl` depuis le Mac est impossible** (6443 fermé) : on utilise `kubectl` sur `kube-1`.
4. **Let's Encrypt HTTP-01** : la validation arrivera sur le port 80 de `kube-1` — compatible avec cette règle.

## 5. Pourquoi Ansible doit tourner sur `kube-1`

Raisonnement complet (ADR 0001) :

| Option | Verdict | Raison |
| --- | --- | --- |
| Ansible depuis le Mac, SSH direct | ❌ | Port 22 fermé, pas de key pair |
| Plugin de connexion `aws_ssm` | ❌ | Utilise `SendCommand`/`StartSession` non interactif + un bucket S3 pour transférer les fichiers |
| SSH tunnelé dans SSM (`AWS-StartSSHSession`) | ❌ | Document SSM refusé |
| **Ansible sur `kube-1`** | ✅ | `kube-1` est joignable (shell interactif SSM) et, étant dans le security group, peut faire du SSH vers les workers sur leurs IP privées |

`kube-1` est donc à la fois **nœud Kubernetes** et **contrôleur Ansible**. La seule étape manuelle est le dépôt de la clé publique sur les workers.

## 6. DNS : sslip.io

`sslip.io` est un service DNS public qui répond à toute requête de la forme `<n'importe-quoi>.<a-b-c-d>.sslip.io` par l'adresse `a.b.c.d`. Avec l'IP `51.21.34.129` :

- `51-21-34-129.sslip.io` → `51.21.34.129`
- `grafana.51-21-34-129.sslip.io` → `51.21.34.129`
- `argocd.51-21-34-129.sslip.io` → `51.21.34.129`

Dans le code : `public_domain: "{{ public_ip | replace('.', '-') }}.sslip.io"` calcule `51-21-34-129.sslip.io`. Il sert de SAN du certificat de l'apiserver et d'issuer Dex (`https://dex.51-21-34-129.sslip.io`). Tous les sous-domaines pointent vers `kube-1`, où Traefik les aiguillera selon le nom d'hôte. Si l'IP publique de `kube-1` changeait, tous les noms et certificats changeraient : d'où l'exigence d'une IP stable.

Let's Encrypt applique des limites de débit (rate limits) strictes en production. Le chapitre 04 des cours recommande d'utiliser l'issuer *staging* pour les tests. Je n'ai pas vérifié comment ces limites s'appliquent précisément à `sslip.io` : à contrôler dans la documentation de Let's Encrypt avant d'émettre beaucoup de certificats.

## 7. L'EFS

EFS (Elastic File System) est un système de fichiers NFS managé. Le sujet en fournit un par groupe. Informations :
- Montage par DNS : `<fs-id>.efs.eu-north-1.amazonaws.com` (résolu vers un *mount target* dans le VPC), port NFS 2049.
- **L'identifiant n'a pas pu être lu** (permission `elasticfilesystem:DescribeFileSystems` refusée). Il faut le prendre dans le sujet ou le mail et le mettre dans `efs_dns`.
- Hypothèse à vérifier : le *mount target* est joignable depuis les 3 nœuds sur le port 2049 (security group du mount target).

## 8. Réseaux IP : vérification de non-chevauchement

| Réseau | CIDR | Remarque |
| --- | --- | --- |
| Nœuds (VPC) | `10.0.0.x` (masque réel non relevé, probablement `10.0.0.0/16` ou `/24`) | |
| Pods | `10.244.0.0/16` | Choisi pour ne pas chevaucher le VPC |
| Services | `10.96.0.0/12` (défaut kubeadm) | Couvre `10.96.0.0` à `10.111.255.255` |

**À vérifier** : le CIDR exact du VPC. S'il couvrait par exemple `10.0.0.0/8`, les CIDR des pods et services chevaucheraient le VPC et provoqueraient des problèmes de routage.
