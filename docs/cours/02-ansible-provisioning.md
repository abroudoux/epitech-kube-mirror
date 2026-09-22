# 02 — Provisionner le cluster avec Ansible ⚠ imposé

## Pourquoi ce chapitre

Le sujet impose explicitement Ansible pour provisionner et déployer le cluster, "de sorte qu'il puisse être détruit et reconstruit de façon reproductible". C'est le premier point du scénario de démonstration live (cadrage §14, point 2) : le jury verra une reconstruction de cluster en direct.

## Ce qu'Ansible doit couvrir

1. **Accès aux VMs** : via AWS SSM Session Manager (pas de SSH direct au départ). Deux options :
   - utiliser le plugin de connexion Ansible pour SSM, ou
   - déployer tes propres clés SSH via SSM une fois connecté (`aws ssm send-command` ou session interactive), puis basculer sur une connexion SSH classique pour le reste du provisioning.
2. **Préparation système** : mise à jour des paquets, désactivation du swap (requis par kubeadm), configuration du noyau (`br_netfilter`, `ip_forward`), installation de containerd.
3. **Installation Kubernetes** : `kubeadm`, `kubelet`, `kubectl` aux mêmes versions sur tous les nœuds.
4. **Init du control plane** sur `kube-1` (`kubeadm init`), puis récupération du token/certificat de jointure.
5. **Jointure des workers** `kube-2` et `kube-3` (`kubeadm join`).
6. **Installation du CNI** (Flannel, Calico ou Cilium).
7. **Montage EFS** sur les nœuds qui en ont besoin (chapitre 06).
8. **Bootstrap minimal des outils** (éventuellement juste ce qu'il faut pour amorcer GitOps — ArgoCD/FluxCD prennent le relais ensuite pour le reste, cf. chapitre 10).

## Structure Ansible conseillée

```text
ansible/
├── ansible.cfg
├── inventories/
│   └── production/
│       ├── hosts.yml          # kube-1 (control-plane), kube-2, kube-3 (workers)
│       └── group_vars/
│           ├── all.yml
│           ├── control_plane.yml
│           └── workers.yml
├── playbooks/
│   ├── site.yml                # playbook principal, inclut les rôles ci-dessous
│   ├── destroy.yml              # reset propre (kubeadm reset)
│   └── join-worker.yml
└── roles/
    ├── common/                  # prérequis système (swap, kernel, containerd)
    ├── control-plane/           # kubeadm init, config kubeconfig
    ├── worker/                  # kubeadm join
    ├── cni/                     # déploiement du CNI
    └── efs/                     # client NFS + montage EFS
```

## Inventaire type

```yaml
# inventories/production/hosts.yml
all:
  children:
    control_plane:
      hosts:
        kube-1:
          ansible_host: <ip privée ou publique stable>
    workers:
      hosts:
        kube-2:
          ansible_host: <ip privée>
        kube-3:
          ansible_host: <ip privée>
```

Utilise les **adresses privées** pour les liens inter-nœuds (elles sont stables), et réserve l'IP publique de `kube-1` uniquement pour l'entrée externe (Ingress/NodePort, DNS, TLS) — c'est un point de risque identifié dans le cadrage (§15).

## Reproductibilité : le vrai critère d'évaluation

Ce qui est jugé, ce n'est pas "est-ce que ça a marché une fois", c'est :

- un autre membre de l'équipe peut relancer `ansible-playbook site.yml` sur des VMs vierges et obtenir un cluster identique ;
- le playbook est **idempotent** (le rejouer sur un cluster déjà up ne casse rien) ;
- il existe un playbook ou une procédure de destruction propre (`kubeadm reset` + nettoyage iptables/CNI) pour repartir de zéro ;
- aucune étape manuelle cachée n'est nécessaire (pas de "il faut aussi lancer cette commande à la main sur kube-2").

## Points de vigilance spécifiques au lab

- Les VMs sont **arrêtées chaque nuit** : ton inventaire et tes rôles doivent tolérer un redémarrage (IP privées stables, mais services à relancer si besoin — `systemctl enable` sur kubelet/containerd).
- Les workers n'ont **pas d'IP publique fixe** : ne mets jamais une IP publique de worker en dur dans l'inventaire ou dans une configuration réseau interne.
- L'accès initial se fait par **IAM Identity Center** (SSO avec l'email de l'école) — prévois comment Ansible obtient un accès non interactif après ce premier login (clé SSH déployée, ou wrapper autour de `aws ssm start-session`).

## Commandes de vérification après provisioning

```bash
kubectl get nodes -o wide          # les 3 nœuds en Ready
kubectl get pods -n kube-system    # CNI, coredns, etc. en Running
kubectl cluster-info
```

## À retenir pour la soutenance

Prépare une démonstration **chronométrée** de `ansible-playbook` de bout en bout sur un cluster vierge (ou simulé) — c'est un livrable explicitement demandé en live, pas seulement en documentation.
