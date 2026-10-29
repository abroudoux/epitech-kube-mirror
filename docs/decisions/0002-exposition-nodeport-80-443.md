# 0002 — Traefik exposé en NodePort 80/443

**Statut :** accepté — 2026-10-29

## Contexte

Le sujet impose une exposition par NodePort sur l'IP publique stable de `kube-1`, mais le security group
n'ouvre que les ports 80 et 443. La plage NodePort par défaut (30000-32767) n'est donc pas joignable.

## Décision

- L'apiserver est configuré avec `--service-node-port-range=80-32767` (kubeadm, `node_port_range`).
- Le Service Traefik utilise `nodePort: 80` et `nodePort: 443`. Le challenge HTTP-01 de cert-manager passe par le port 80.

## Conséquences

- **Toujours fixer `nodePort` explicitement** : avec cette plage, une allocation automatique pourrait tomber sur un port système (6443, 10250...).
- Cette option est posée dès `kubeadm init` : la changer ensuite demande de retoucher le control plane.
