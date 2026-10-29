# 0001 — Ansible s'exécute depuis kube-1

**Statut :** accepté — 2026-10-29

## Contexte

Le rôle IAM étudiant (`kubequest2-student`) n'autorise que la session SSM shell interactive par défaut.
`ssm:SendCommand`, `AWS-StartNonInteractiveCommand` et `AWS-StartSSHSession` sont refusés. Le security
group n'ouvre que les ports 80 et 443 sur Internet (pas de port 22), et les instances n'ont pas de key pair.
Ansible ne peut donc pas se connecter aux nœuds depuis un poste de travail.

## Options

1. Plugin `community.aws.aws_ssm` : demande `SendCommand`/S3, refusé.
2. SSH tunnelé dans SSM : demande `StartSSHSession`, refusé.
3. **Ansible sur kube-1**, qui joint `kube-2`/`kube-3` en SSH par IP privée (tout le trafic interne est autorisé dans le security group).

## Décision

Option 3. `kube-1` est le contrôleur Ansible (`ansible_connection: local`) ; le dépôt y est cloné, une clé SSH
dédiée est déposée sur les workers. Les IP privées sont stables, aucune IP publique de worker n'est utilisée.

## Conséquences

- Le premier accès (déposer la clé publique sur les workers) reste manuel, via `task connect`. À documenter comme seule étape manuelle de bootstrap.
- Un autre membre rejoue la procédure depuis kube-1 : reproductible.
- Les VM sont arrêtées chaque nuit : tout reste valable après redémarrage (IP privées stables, services `enable`).
