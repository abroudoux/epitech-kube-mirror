# Ansible : installation du cluster

Ce dossier installe le cluster Kubernetes (kubeadm) sur `kube-1`, `kube-2`, `kube-3`.
Il grandit à chaque commit. À la fin, ce fichier décrit toute la structure.

## Les dossiers

| Dossier | Rôle | Question à laquelle il répond |
|---|---|---|
| `inventories/` | La liste des machines et la façon de s'y connecter | **Où** et **comment** me connecter ? |
| `group_vars/` | Les valeurs de configuration (versions, plages réseau, secrets chiffrés) | **Avec quelles valeurs** ? |
| `roles/` | Une brique réutilisable par sujet (containerd, kubeadm, Calico...) | **Comment** installer cette brique ? |
| `playbooks/` | Les points d'entrée qu'on lance | **Quelles briques, sur quelles machines, dans quel ordre** ? |
| `ansible.cfg` | Réglages d'Ansible pour ce projet | |

## Le principe

```
playbook  =  sur quel groupe de machines  +  quels rôles, dans quel ordre
rôle      =  les tâches pour installer une brique
inventaire = les machines et la connexion  (seule chose qui change entre un run
             depuis le Mac par SSM et un run depuis kube-1 par SSH)
```

## Avancement

- [x] 1. Squelette
