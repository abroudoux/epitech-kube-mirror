# Cluster Kubernetes : décisions à prendre avant l'installation

Ce document liste les décisions à prendre **avant** d'installer le cluster. Ce sont des choix difficiles ou coûteux à changer ensuite : il faudrait réinstaller le cluster. Chaque décision est numérotée pour pouvoir s'y référer facilement.

**Statut : toutes les décisions sont prises, en attente de relecture par l'équipe.**

## Notre environnement

Ce qui est imposé ou déjà fixé, et qui limite nos choix :

- **3 machines AWS** : `kube-1` (control plane + worker), `kube-2` et `kube-3` (workers). Un seul control plane.
- **Petites machines** : 2 vCPU et ~4 Go de RAM chacune, architecture **ARM64** (les images de conteneurs doivent exister en ARM64).
- **Accès uniquement via AWS SSM** : pas de SSH depuis Internet.
- **Depuis Internet, seuls les ports 80 et 443 sont ouverts.** L'API Kubernetes (port 6443) n'est pas joignable de l'extérieur.
- **IP publique stable seulement pour `kube-1`.** Celles des workers changent à chaque démarrage. Les IP privées sont stables pour tous.
- **Un EFS partagé est déjà monté** sur les 3 machines (`/mnt/efs`).
- **Les machines sont éteintes chaque soir.**
- **Imposé par le sujet** : installation avec Ansible, OIDC via dex, policies d'admission natives, aucun secret en clair dans Git.

## 1. Les décisions

### Méthode

| N° | Question | Options | À savoir | Décision |
|---|---|---|---|---|
| 1 | Quel outil pour installer le cluster ? | Kubespray · kubeadm écrit à la main · autre distribution (k3s, RKE2) | Le sujet impose Ansible, pas un outil précis. Kubespray ne liste pas officiellement Amazon Linux 2023 (notre OS). | **Playbooks Ansible écrits par nous, avec kubeadm.** Pour apprendre et maîtriser l'installation. |
| 2 | Comment intégrer l'outil à notre repo ? | Sous-module git · collection Ansible · copie du code | Il faut figer la version pour pouvoir reconstruire à l'identique. | **Code écrit par l'équipe** : pas d'outil externe à intégrer. |
| 3 | Quelle version de Kubernetes ? | La plus récente supportée par l'outil · une version plus ancienne | Minimum 1.30 (pour les policies d'admission). Une version plus ancienne permet de tester une mise à jour, demandée en bonus. | **La plus récente moins une** : **1.36** (la dernière étant la 1.37), pour pouvoir tester une mise à jour. |
| 4 | Un ou deux repos ? | Un repo avec deux dossiers (infra / application) · deux repos | Le sujet autorise les deux. ArgoCD devra pouvoir lire le repo. | **Un repo, deux dossiers** (`infra/` et `app/`). Plus simple à trois, un seul repo à surveiller pour ArgoCD. |
| 5 | Comment protéger les secrets d'Ansible ? | ansible-vault · variables d'environnement · fichier hors Git | Aucun secret en clair dans Git. Le mot de passe du vault doit être partagé hors de Git. | **ansible-vault.** |
| 6 | Depuis où lancer Ansible ? | Depuis nos postes (plugin `aws_ssm`) · depuis `kube-1` en SSH · les deux selon le cas | SSM interdit le SSH direct et la redirection de port. Nos mesures : `aws_ssm` coûte ~5 s par tâche, `kube-1` en SSH ~0,6 s (environ 9 fois plus rapide). | **Les deux** : le bootstrap de `kube-1` se fait depuis nos postes via SSM, puis l'installation du cluster se lance depuis `kube-1` en SSH (dans tmux). |

### Architecture du cluster

| N° | Question | Options | À savoir | Décision |
|---|---|---|---|---|
| 7 | Quels rôles pour les nœuds ? | `kube-1` fait aussi tourner des applications, ou est réservé au contrôle (taint) · emplacement d'etcd | La topologie est imposée : un seul control plane, `kube-1` aussi worker. `kube-1` n'a que ~4 Go de RAM. | **`kube-1` control plane et worker, sans taint.** Protection par des réservations de ressources du kubelet et des requests/limits sur tous les pods. etcd sur `kube-1` (un seul control plane). Un taint pourra être ajouté plus tard. |
| 8 | Quelle adresse pour l'API Kubernetes ? | IP privée de `kube-1` · IP publique · nom DNS (sslip.io) | Cette adresse est écrite dans la config de tous les nœuds. Le port 6443 est fermé depuis Internet. | **IP privée de `kube-1`** (`10.0.0.56:6443`). Stable et simple. L'IP publique et un nom sslip.io pourront être ajoutés au certificat de l'API. |
| 9 | Quelles plages d'adresses pour les pods et services ? | Valeurs usuelles de kubeadm / Flannel · autres plages | Ne doivent pas chevaucher le réseau AWS (`10.0.0.0/24`). Changement impossible sans réinstaller. | **Pods : `10.244.0.0/16`. Services : `10.96.0.0/12`.** Valeurs les plus documentées, sans chevauchement avec le VPC. |
| 10 | Quel réseau pour les pods (CNI) ? | Calico · Cilium · Flannel | AWS vérifie l'origine des paquets, donc un mode avec encapsulation est nécessaire. Les NetworkPolicies sont un bonus du sujet. Changement impossible sans réinstaller. | **Calico en mode VXLAN.** Permet les NetworkPolicies (bonus), assez léger pour nos machines. Flannel n'a pas de NetworkPolicies, Cilium est trop lourd pour 4 Go. |
| 11 | Sur quels ports exposer l'Ingress ? | Ports 80 et 443 · ports élevés (NodePort) | Seuls 80 et 443 sont ouverts depuis Internet. Let's Encrypt en a besoin. | **Plage NodePort élargie à `80-32767`**, pour que Traefik écoute directement sur les ports 80 et 443. |
| 12 | Quel nom pour l'issuer OIDC, et quand l'activer ? | Dès l'installation · plus tard (jalon 3) | Le sujet impose OIDC via dex. Le nom choisi est écrit dans la config de l'API Kubernetes. | **Dès l'installation**, avec un fichier de configuration d'authentification (`AuthenticationConfiguration`). Issuer : `https://dex.51-21-34-129.sslip.io`. |
| 13 | Chiffrer les secrets stockés dans etcd ? | Oui · non | Activable plus tard, mais il faut alors réécrire tous les secrets. | **Oui, avec `secretbox`.** La clé est dans l'ansible-vault et sauvegardée avec etcd. |
| 14 | Que mettre sur l'EFS, que garder en local ? | Tout sur l'EFS · seulement certaines données · stockage local pour le reste | L'EFS est lent pour les bases de données et les métriques. Le sujet impose un volume sur l'EFS pour les données persistantes. Le driver CSI EFS d'AWS demande des droits que notre rôle n'a pas. | **Mixte.** EFS pour ce qui doit survivre à la perte d'un nœud (données de l'application). Disque local pour le reste (Prometheus, Loki). L'EFS est branché par un **provisioner NFS dynamique** : un volume est créé automatiquement pour chaque demande, sans préparer de PV à la main. |

## 2. Valeurs par défaut validées

Ces valeurs sont retenues :

- Noms des nœuds : `kube-1`, `kube-2`, `kube-3`
- Pas d'intégration cloud AWS (le sujet interdit le load balancer dédié)
- Mode de kube-proxy : celui par défaut (iptables)
- IPv4 uniquement
- Nom de domaine du cluster : `cluster.local`
- Runtime de conteneurs : containerd
- Données sur le disque de chaque machine (30 Go)
- Réservation de ressources par nœud : **fixée explicitement dans la config du kubelet** (valeurs à définir), pour protéger etcd et l'API sur `kube-1`
- Certificats internes : valables 1 an avec kubeadm, **renouvelés à la main ou lors d'une mise à jour du cluster**
- Journal d'audit de l'API : désactivé
- Extensions (addons) : aucune à l'installation (kubeadm pose seulement CoreDNS et kube-proxy), le reste est déployé via GitOps

## 3. Décisions reportées

Ces sujets n'empêchent pas d'installer le cluster. Ils seront traités plus tard :

| Sujet | Quand |
|---|---|
| Nom du client OIDC (identique dans l'API et dans dex) | Avant le déploiement de dex |
| Ingress classique ou Gateway API | Jalon 2 |
| Certificats Let's Encrypt | Jalon 2 |
| Droits d'accès (RBAC) | Jalon 3 |
| Policies d'admission et sécurité des pods | Jalon 3 |
| Conventions de labels et de namespaces | Jalon 3 |
| Gestion des secrets du cluster (External Secrets) | Jalon 3 |
| Solution de stockage local (Prometheus, Loki) | Avec les composants concernés |
| Installation d'ArgoCD | Jalon 5 |
| Registry privé | Jalon 6 |
| Comportement au redémarrage quotidien des machines | À vérifier après l'installation |
