# 0003 — Socle technique du cluster

**Statut :** accepté — 2026-10-29

| Sujet | Choix | Raison |
| --- | --- | --- |
| OS des nœuds | Amazon Linux 2023 (imposé par l'AMI), `dnf` | Fourni par le lab |
| Architecture | **arm64** (`t4g.medium`, 2 vCPU / 4 Gio) | Fourni par le lab ; toutes les images doivent être multi-arch ou arm64 |
| Runtime | containerd (cgroup systemd) | Standard kubeadm |
| Kubernetes | 1.31 via `pkgs.k8s.io` | ≥ 1.30 pour `ValidatingAdmissionPolicy` GA ; versions figées par `exclude=` |
| CNI | Calico (opérateur Tigera), CIDR pods `10.244.0.0/16` | Supporte les NetworkPolicy (bonus) |
| kube-1 | control plane **et** worker (`taints: []`) | Contrainte du sujet |
| Liens inter-nœuds | IP privées uniquement (`--node-ip`) | Les IP publiques des workers varient |
| OIDC | Dex fédéré à Keycloak ; flags injectés par `oidc_enabled` | Dex imposé par le sujet, Keycloak retenu comme IdP |

## Impact capacité

`ARCHITECTURE.md` suppose des `t3.xlarge`. Les nœuds réels totalisent 6 vCPU / 12 Gio (4 Gio par nœud,
dont une partie pour le système et kubelet). Le budget de ~5,8 Gio de requests reste faisable mais sans marge
confortable : surveiller les requests de Keycloak, Prometheus et Loki.
