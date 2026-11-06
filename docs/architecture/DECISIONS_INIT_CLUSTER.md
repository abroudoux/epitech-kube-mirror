# Cluster Kubernetes : décisions à prendre avant l'installation

Ce document liste les décisions à prendre **avant** d'installer le cluster. Ce sont des choix difficiles ou coûteux à changer ensuite : il faudrait réinstaller le cluster. Chaque décision est numérotée pour pouvoir s'y référer facilement.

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

## 1. Les décisions à prendre

### Méthode

| N° | Question | Options | À savoir | Décision |
|---|---|---|---|---|
| 1 | Quel outil pour installer le cluster ? | Kubespray · kubeadm écrit à la main · autre distribution (k3s, RKE2) | Le sujet impose Ansible, pas un outil précis. Kubespray ne liste pas officiellement Amazon Linux 2023 (notre OS). | |
| 2 | Comment intégrer l'outil à notre repo ? | Sous-module git · collection Ansible · copie du code | Il faut figer la version pour pouvoir reconstruire à l'identique. | |
| 3 | Quelle version de Kubernetes ? | La plus récente supportée par l'outil · une version plus ancienne | Minimum 1.30 (pour les policies d'admission). Une version plus ancienne permettrait de tester une mise à jour, demandée en bonus. | |
| 4 | Un ou deux repos ? | Un repo avec deux dossiers (infra / application) · deux repos | Le sujet autorise les deux. ArgoCD devra pouvoir lire le repo. | |
| 5 | Comment protéger les secrets d'Ansible ? | ansible-vault · variables d'environnement · fichier hors Git | Aucun secret en clair dans Git. Le mot de passe du vault doit être partagé hors de Git. | |
| 6 | Depuis où lancer Ansible ? | Depuis nos postes (plugin `aws_ssm`) · depuis `kube-1` en SSH · les deux selon le cas | SSM interdit le SSH direct et la redirection de port. `aws_ssm` fonctionne mais coûte ~5 s par tâche (1 à 2 h estimées pour une installation). Des tests comparatifs sont en cours. | |

### Architecture du cluster

| N° | Question | Options | À savoir | Décision |
|---|---|---|---|---|
| 7 | Quels rôles pour les nœuds ? | `kube-1` fait aussi tourner des applications, ou est réservé au contrôle (taint) · emplacement d'etcd | La topologie est imposée : un seul control plane, `kube-1` aussi worker. `kube-1` n'a que ~4 Go de RAM. | |
| 8 | Quelle adresse pour l'API Kubernetes ? | IP privée de `kube-1` · IP publique · nom DNS (sslip.io) | Cette adresse est écrite dans la config de tous les nœuds. Le port 6443 est fermé depuis Internet. | |
| 9 | Quelles plages d'adresses pour les pods et services ? | Valeurs par défaut de l'outil (`10.233.0.0/18` et `10.233.64.0/18`) · autres plages | Ne doivent pas chevaucher le réseau AWS (`10.0.0.0/24`). Changement impossible sans réinstaller. | |
| 10 | Quel réseau pour les pods (CNI) ? | Calico · Cilium · Flannel | AWS vérifie l'origine des paquets, donc un mode avec encapsulation est nécessaire. Les NetworkPolicies sont un bonus du sujet. Changement impossible sans réinstaller. | |
| 11 | Sur quels ports exposer l'Ingress ? | Ports 80 et 443 · ports élevés (NodePort) | Seuls 80 et 443 sont ouverts depuis Internet. Let's Encrypt en a besoin. | |
| 12 | Quel nom pour l'issuer OIDC, et quand l'activer ? | Dès l'installation · plus tard (jalon 3) | Le sujet impose OIDC via dex. Le nom choisi est écrit dans la config de l'API Kubernetes. | |
| 13 | Chiffrer les secrets stockés dans etcd ? | Oui · non | Beaucoup plus simple à activer dès l'installation qu'après. | |
| 14 | Que mettre sur l'EFS, que garder en local ? | Tout sur l'EFS · seulement certaines données · stockage local pour le reste | L'EFS est lent pour les bases de données et les métriques. Le sujet impose un volume sur l'EFS pour les données persistantes. | |

## 2. Valeurs par défaut proposées

Nous proposons de garder ces valeurs, sauf objection :

- Noms des nœuds : `kube-1`, `kube-2`, `kube-3`
- Pas d'intégration cloud AWS (le sujet interdit le load balancer dédié)
- Mode de kube-proxy : celui par défaut de l'outil
- IPv4 uniquement
- Nom de domaine du cluster : `cluster.local`
- Runtime de conteneurs : containerd
- Données sur le disque de chaque machine (30 Go)
- Réservation de ressources par nœud : valeurs par défaut, à ajuster après l'installation
- Certificats internes : renouvellement automatique
- Journal d'audit de l'API : désactivé
- Extensions (addons) de l'outil : toutes désactivées, le reste est déployé via GitOps

## 3. Décisions reportées

Ces sujets n'empêchent pas d'installer le cluster. Ils seront traités plus tard :

| Sujet | Quand |
|---|---|
| Ingress classique ou Gateway API | Jalon 2 |
| Certificats Let's Encrypt | Jalon 2 |
| Droits d'accès (RBAC) | Jalon 3 |
| Policies d'admission et sécurité des pods | Jalon 3 |
| Conventions de labels et de namespaces | Jalon 3 |
| Gestion des secrets du cluster (External Secrets) | Jalon 3 |
| Installation d'ArgoCD | Jalon 5 |
| Registry privé | Jalon 6 |
| Comportement au redémarrage quotidien des machines | À vérifier après l'installation |
