# Provisionnement du cluster (Jalon 1)

Le cluster se construit avec Ansible, **exécuté depuis kube-1** (cf. [décision 0001](../decisions/0001-ansible-depuis-kube-1.md)).

## Prérequis

- Compte AWS : profil `kubequest` (`aws configure sso`, SSO en `eu-west-3`, région par défaut `eu-north-1`), plugin `session-manager-plugin`.
- Les 3 VM démarrées (arrêtées chaque soir) : `aws ec2 start-instances --profile kubequest --region eu-north-1 --instance-ids <ids>`.
- Variable `efs_dns` renseignée dans `ansible/inventories/production/group_vars/all.yml`.

## 1. Bootstrap du contrôleur (une fois)

```bash
task login
task connect NODE=kube-1        # session SSM
```

Sur kube-1 : récupérer le dépôt, puis lancer `scripts/bootstrap-controller.sh` (installe `ansible-core`, les collections et génère `~/.ssh/kube_ed25519`).
Ajouter la clé publique affichée dans `~/.ssh/authorized_keys` de `kube-2` et `kube-3` (`task connect NODE=kube-2`, puis `NODE=kube-3`).

## 2. Provisionner

```bash
cd ansible
ansible k8s -m ping             # les 3 nœuds répondent
ansible-playbook playbooks/site.yml
```

`site.yml` enchaîne : `common` (swap, noyau, containerd, kubeadm) → `control_plane` (`kubeadm init`) → `worker` (`kubeadm join`) → `cni` (Calico) → `efs` → `verify`.
Les étapes sont idempotentes (`creates:`) : le rejouer sur un cluster existant ne casse rien.

## 3. Vérifier

```bash
kubectl get nodes -o wide       # 3 nœuds Ready, INTERNAL-IP en 10.0.0.x
kubectl get pods -A
df -h /mnt/efs                  # EFS monté sur chaque nœud
```

## Reconstruire

```bash
ansible-playbook playbooks/destroy.yml   # kubeadm reset + nettoyage CNI / iptables
ansible-playbook playbooks/site.yml
```

## Diagnostic

| Symptôme | Piste |
| --- | --- |
| `ansible k8s -m ping` échoue sur un worker | clé publique absente de `authorized_keys`, ou VM arrêtée |
| `dnf` échoue sur un worker | pas d'accès Internet (pas d'IP publique) : vérifier NAT / route |
| Nœud `NotReady` | `journalctl -u kubelet`, Calico encore en démarrage |
| `kubeadm join` expire | le token dure 24 h ; relancer `site.yml` en régénère un |
