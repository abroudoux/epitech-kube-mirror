#!/usr/bin/env bash
# À exécuter UNE FOIS sur kube-1 (session SSM) : en fait le contrôleur Ansible.
# Le rôle étudiant interdit SendCommand / StartSSHSession : Ansible doit donc
# tourner depuis kube-1, qui joint kube-2/kube-3 en SSH par IP privée.
set -euo pipefail

sudo dnf install -y ansible-core git
ansible-galaxy collection install community.general ansible.posix

KEY=~/.ssh/kube_ed25519
mkdir -p ~/.ssh && chmod 700 ~/.ssh
[ -f "$KEY" ] || ssh-keygen -t ed25519 -N "" -f "$KEY"

echo
echo "=== Clé publique à ajouter dans ~/.ssh/authorized_keys de kube-2 ET kube-3 ==="
cat "$KEY.pub"
