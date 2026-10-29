# 08 — Le déroulé complet, les limites et la soutenance

## 1. Le déroulé de bout en bout (ce qui se passera quand on lancera tout)

### Phase 0 — Depuis ton Mac
1. `task login` : jetons SSO valides.
2. Démarrer les VM si elles sont arrêtées : `aws ec2 start-instances --profile kubequest --region eu-north-1 --instance-ids i-020d7cbfd7d0c1232 i-0f4d53ef42139ad6a i-0ffe3e1672f7a85f5`. Attendre qu'elles soient `Online` dans SSM (≈ 1 minute après `running`).
3. Amener le dépôt sur `kube-1` (clone avec token GitHub, ou copie manuelle).

### Phase 1 — Bootstrap (une fois, sur kube-1 puis sur les workers)
4. `task connect NODE=kube-1`, passer en `ec2-user`, lancer `scripts/bootstrap-controller.sh`.
5. Copier la clé publique affichée, `task connect NODE=kube-2` puis `NODE=kube-3` : l'ajouter à `~/.ssh/authorized_keys`.
6. Renseigner `efs_dns` dans `group_vars/all.yml`.
7. Sur kube-1 : `cd ansible && ansible k8s -m ping` → 3 × `pong`.

### Phase 2 — `ansible-playbook playbooks/site.yml`
8. **common** (3 nœuds en parallèle) : swap, modules, sysctl, paquets (téléchargement `dnf`), dépôt Kubernetes, kubelet/kubeadm/kubectl, containerd configuré et redémarré.
9. **control_plane** (kube-1) : `kubeadm init` (2 à 4 minutes) ; pods statiques ; CoreDNS/kube-proxy déployés ; kubeconfig copié ; commande de join générée.
10. **worker** (kube-2, kube-3) : `kubeadm join` ; certificats ; kubelet démarre.
11. **cni** (kube-1) : opérateur Calico + ressources ; `calico-node` démarre sur chaque nœud ; les nœuds passent `Ready`.
12. **efs** (3 nœuds) : montage de `/mnt/efs`.
13. **verify** : attente `Ready` ; affichage des nœuds et pods.

### Résultat attendu
```
$ kubectl get nodes -o wide
NAME     STATUS   ROLES           VERSION   INTERNAL-IP   OS-IMAGE
kube-1?  Ready    control-plane   v1.31.x   10.0.0.56     Amazon Linux 2023
...      Ready    <none>          v1.31.x   10.0.0.93     ...
...      Ready    <none>          v1.31.x   10.0.0.203    ...
```
(Les noms de nœuds dépendent du `hostname` des instances — probablement `ip-10-0-0-56.eu-north-1.compute.internal` — car on ne fixe pas `nodeRegistration.name`. À confirmer ; si on veut `kube-1`, il faut ajouter `nodeRegistration.name` et `hostnamectl set-hostname`.)

## 2. Pourquoi ça survit au redémarrage des VM

| Élément | Après un arrêt/démarrage |
| --- | --- |
| IP privées `10.0.0.x` | conservées → certificats de l'apiserver (SAN `10.0.0.56`) et `--node-ip` toujours valides |
| IP publique de kube-1 | conservée (élastique) → noms sslip.io inchangés |
| `containerd`, `kubelet` | `enabled` → relancés au boot |
| Pods statiques du control plane | relancés par kubelet depuis `/etc/kubernetes/manifests/` |
| etcd | données dans `/var/lib/etcd` (disque EBS) → conservées |
| Modules et sysctl | persistants (`modules-load.d`, `sysctl.d`) |
| Montage EFS | `fstab` avec `_netdev` |
| Pods applicatifs | recréés par les contrôleurs (Deployments) |
| Jetons de join | expirés (24 h) mais inutiles : les nœuds ont déjà leurs certificats |

Point d'attention : les certificats de kubeadm sont valables **1 an** ; le renouvellement automatique a lieu lors d'une mise à jour (`kubeadm upgrade`). Sans objet pour la durée du projet.

## 3. Modes de panne probables et diagnostic

| Symptôme | Cause probable | Vérification / remède |
| --- | --- | --- |
| `ansible k8s -m ping` : `Permission denied (publickey)` sur un worker | Clé publique absente ou mal copiée | `cat ~/.ssh/authorized_keys` sur le worker ; droits 700/600 |
| `ping` : `Connection timed out` | VM arrêtée, ou mauvaise IP dans l'inventaire | `aws ec2 describe-instances ...`, vérifier `10.0.0.x` |
| `dnf` échoue sur un worker (« Cannot download ... ») | Pas de sortie Internet (pas d'IP publique ni de NAT) | `curl -I https://pkgs.k8s.io` sur le worker ; sinon route/NAT à demander |
| `kubeadm init` : « [ERROR Swap] » | Swap actif | `swapon --show`, rejouer `common` |
| `kubeadm init` : « bridge-nf-call-iptables does not exist » | `br_netfilter` non chargé | `lsmod \| grep br_netfilter` |
| `kubeadm init` : timeout `wait-control-plane` | containerd/cgroup mal configuré, ou kubelet en erreur | `journalctl -u kubelet -n 100`, `crictl ps -a`, vérifier `SystemdCgroup = true` |
| Après un `init` raté, `site.yml` « réussit » mais pas de cluster | `admin.conf` existe → `creates` saute l'init | `destroy.yml` puis `site.yml` |
| Nœuds `NotReady` | CNI pas prêt | `kubectl get pods -n calico-system`, `kubectl describe node` |
| `calico-node` en `CrashLoopBackOff` | CIDR incohérent, ou VXLAN bloqué | `kubectl logs -n calico-system ds/calico-node` ; vérifier que `pod_cidr` = CIDR Calico |
| `kubeadm join` : « token ... not found » | Jeton expiré | rejouer `site.yml` (régénère un jeton) |
| Montage EFS : `mount.nfs4: Connection timed out` | Security group du mount target ne laisse pas passer 2049, ou mauvais DNS | `nc -zv <efs_dns> 2049`, `dig <efs_dns>` |
| Montage EFS : `access denied by server` | Permissions/politique EFS | `showmount` n'existe pas en NFS4 ; voir la politique de l'EFS |
| `playbook: 'dict object' has no attribute 'kubeadm_join_command'` | `kube-1` exclu du run (`-l`) | relancer sans limiter |
| `ModuleNotFoundError` / modules inconnus | Collections non installées | `ansible-galaxy collection install -r requirements.yml` |

Commandes de diagnostic générales (sur kube-1) :
```bash
kubectl get nodes -o wide
kubectl get pods -A
kubectl describe node <nom>
journalctl -u kubelet -f
sudo crictl ps -a        # conteneurs vus par containerd
sudo crictl logs <id>
```

## 4. Limites connues et dettes techniques

| Sujet | Limite |
| --- | --- |
| Exécution | **Rien n'a tourné sur les nœuds** : des erreurs de détail sont probables au premier run |
| EFS | `efs_dns` à renseigner ; montage simple NFS sans TLS ; pas encore relié à Kubernetes (PV/CSI au J7) |
| Version de Kubernetes | Dernier patch 1.31.x au moment du run, non épinglé |
| Noms de nœuds | Non fixés (hostname EC2 par défaut) |
| Single control plane | Un seul control plane : si kube-1 tombe, l'API tombe (accepté par le sujet) |
| etcd | Pas de sauvegarde automatique d'etcd (possible tâche de CronJob/ops) |
| Sécurité | `StrictHostKeyChecking=no` ; clé SSH sans mot de passe ; `ec2-user` avec sudo sans mot de passe |
| Secrets | Aucun secret dans le dépôt pour l'instant ; la stratégie External Secrets viendra avec le J4 |
| `destroy.yml` | Ne supprime pas les interfaces virtuelles (`cni0`, `vxlan.calico`) ni les paquets |
| `verify.yml` | Ne vérifie pas explicitement le nombre de nœuds (3) |
| Dex | Pas encore déployé : `oidc_enabled: false` |
| Dépôt | Rien de commité ; la branche `feat/ansible-cluster-provisioning` existe |
| Conventions | Conventions de branches/revue du cadrage (§17) non définies |
| Mémoire projet | Contient deux erreurs/lacunes (date de deadline mal écrite ; Dex absent) |

## 5. Questions de soutenance probables et éléments de réponse

**Q1. Pourquoi Ansible tourne-t-il depuis `kube-1` ?**
Le rôle IAM n'autorise que la session shell SSM interactive ; `SendCommand` et le tunnel SSH sont refusés, et le security group ferme le port 22. `kube-1` est le seul point d'entrée et il joint les workers en SSH par IP privée. (ADR 0001)

**Q2. Qu'est-ce qui rend l'installation reproductible ?**
Rôles idempotents (`creates:`, modules d'état), versions figées par branche (`v1.31`, Calico `v3.28.2`), `destroy.yml` pour repartir de zéro, `verify.yml` comme critère d'acceptation, tout dans Git.

**Q3. Pourquoi aucune IP publique de worker n'est utilisée ?**
Elles varient à chaque redémarrage (et n'existent même pas ici). Tout passe par les IP privées : `--node-ip`, `advertiseAddress`, inventaire. Seule l'IP élastique de kube-1 sert d'entrée externe.

**Q4. Que fait `kubeadm init` ?**
Voir document 06 : preflight, CA et certificats, kubeconfigs, pods statiques (etcd, apiserver, controller-manager, scheduler), kubelet, config stockée dans un ConfigMap, bootstrap token, CoreDNS et kube-proxy.

**Q5. Comment un worker rejoint-il le cluster en sécurité ?**
Jeton de bootstrap à durée limitée + empreinte de la CA (`--discovery-token-ca-cert-hash`) pour authentifier l'apiserver ; puis TLS bootstrap : CSR signée par le controller-manager ; le nœud obtient un certificat client propre.

**Q6. Pourquoi un CNI, et pourquoi Calico ?**
Kubernetes impose un réseau plat pod-à-pod sans NAT mais n'en fournit pas. Calico supporte les NetworkPolicy (bonus) et fonctionne en arm64 avec VXLAN.

**Q7. Pourquoi `SystemdCgroup = true` ?**
Kubelet et le runtime doivent utiliser le même driver de cgroups (systemd) ; sinon instabilité.

**Q8. Pourquoi la plage NodePort 80-32767 ?**
Seuls 80/443 sont ouverts sur Internet ; le sujet impose NodePort. Il faut que Traefik puisse être un NodePort 80 et 443. (ADR 0002)

**Q9. Pourquoi `taints: []` ?**
kube-1 doit aussi être worker. Par défaut kubeadm interdit aux pods applicatifs de s'y exécuter (taint NoSchedule).

**Q10. Pourquoi dans les SAN du certificat l'IP publique et le domaine sslip.io ?**
Pour que l'API soit joignable et validée TLS via ces noms (plus tard, ex. `kubectl` depuis un poste avec port ouvert, ou outils externes).

**Q11. Comment l'OIDC sera-t-il couvert ?**
Dex fédéré à Keycloak ; flags `--oidc-*` de l'apiserver déjà prévus dans le template (`oidc_enabled`) ; groupes via claim `groups` → RBAC. À déployer au J4.

**Q12. Que se passe-t-il au redémarrage nocturne ?**
Voir section 2 : IP stables, services enabled, état dans etcd et sur EBS, EFS remonté.

**Q13. Quelles limites de capacité ?**
3 × t4g.medium (2 vCPU, 4 Gio, arm64) : suffisant pour le socle mais serré avec Keycloak + kube-prometheus + Loki ; images arm64 obligatoires.

## 6. Prochaines étapes concrètes

1. Valider le Jalon 1 en vrai : bootstrap, `ansible k8s -m ping`, `site.yml`, `verify`, corriger les erreurs du premier run.
2. Renseigner `efs_dns` (sujet/mail) et tester le montage.
3. Lire le PDF du sujet (`brew install poppler`) pour recouper exigences et identifiants.
4. Commiter la branche (`feat:`), ouvrir une PR vers `develop`, la faire relire (« défini terminé » du cadrage).
5. Mettre à jour la mémoire du projet (ARM64, restrictions IAM, Amazon Linux, région SSO).
6. Jalon 2 : Traefik (NodePort 80/443) + cert-manager (issuer *staging* d'abord) + un service de test en HTTPS.
7. Prévoir Dex dès maintenant dans le planning (J4, mais OIDC impacte `kubeadm init`).
8. Trancher le CIDR du VPC (vérifier non-chevauchement) et fixer les noms de nœuds.
