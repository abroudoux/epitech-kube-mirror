# Explications détaillées du dépôt Kube

Ce dossier sert à **comprendre et savoir expliquer** tout le dépôt, jusque sous le capot. Il couvre :

- ce qui a été fait, dans l'ordre et avec les raisons (y compris les erreurs et les découvertes) ;
- chaque fichier et chaque dossier du dépôt, sans exception ;
- le fonctionnement technique de tout ce qui a été implémenté (Ansible, kubeadm, Calico, EFS, AWS SSM...) ;
- des questions types de soutenance, avec des éléments de réponse.

## Ordre de lecture

| # | Fichier | Contenu |
| --- | --- | --- |
| 01 | [01-chronologie.md](01-chronologie.md) | Tout ce qui a été fait, dans l'ordre, y compris les impasses |
| 02 | [02-cartographie-du-repo.md](02-cartographie-du-repo.md) | Chaque dossier et chaque fichier du dépôt : rôle, origine, état Git |
| 03 | [03-documentation-existante.md](03-documentation-existante.md) | Les documents de `docs/` (cadrage, architecture, jalons, cours) expliqués un par un, et leurs incohérences |
| 04 | [04-aws-et-reseau.md](04-aws-et-reseau.md) | Compte AWS, SSO, SSM, instances, réseau, security group : les contraintes qui ont façonné la solution |
| 05 | [05-ansible-fondamentaux.md](05-ansible-fondamentaux.md) | Les concepts Ansible utilisés ici, `ansible.cfg`, inventaire et variables ligne par ligne |
| 06 | [06-roles-sous-le-capot.md](06-roles-sous-le-capot.md) | Chaque rôle, chaque tâche, ce qui se passe réellement sur les nœuds (kubeadm, Calico, EFS) |
| 07 | [07-taskfile-scripts-decisions.md](07-taskfile-scripts-decisions.md) | `Taskfile.yml`, le script de bootstrap et les trois décisions (ADR) |
| 08 | [08-flux-complet-et-soutenance.md](08-flux-complet-et-soutenance.md) | Le déroulé de bout en bout, les modes de panne, les limites, les questions de soutenance |

## État d'avancement en une phrase

Le **code du Jalon 1** (cluster Kubernetes reproductible avec Ansible) est écrit et sa syntaxe est validée, mais il **n'a pas encore été exécuté sur les nœuds**. Les 3 VM sont démarrées, l'authentification AWS fonctionne, mais le bootstrap du contrôleur Ansible sur `kube-1` reste à faire.

## Légende utilisée dans ces documents

- **Fait et vérifié** : testé réellement (commande exécutée, résultat vu).
- **Écrit, non exécuté** : le code existe mais n'a jamais tourné sur les nœuds.
- **À faire** : pas encore commencé.
- **Hypothèse** : je pars d'une supposition raisonnable qui n'a pas pu être confirmée.
