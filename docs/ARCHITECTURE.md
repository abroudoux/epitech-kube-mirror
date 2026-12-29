# 🏗️ KUBE - Architecture Détaillée

**Configuration choisie:**
- Ingress: **Traefik**
- OIDC: **Keycloak**
- Secrets: **External Secrets**
- Monitoring: **kube-prometheus**
- Dashboard: **Headlamp**
- GitOps: **ArgoCD**

---

## Vue d'ensemble du Cluster

```
┌─────────────────────────────────────────────────────────────────────┐
│                        AWS VPC Private Network                      │
│                                                                     │
│  ┌──────────────────────────────────────────────────────────────┐ │
│  │                    Kubernetes Cluster (v1.28+)               │ │
│  │                                                              │ │
│  │  kube-1 (Control Plane + Worker)                            │ │
│  │  ├─ API Server, etcd, Scheduler, Controller Manager        │ │
│  │  └─ kubelet + kube-proxy                                    │ │
│  │                                                              │ │
│  │  kube-2 (Worker)  │  kube-3 (Worker)                        │ │
│  │  ├─ kubelet       │  ├─ kubelet                              │ │
│  │  └─ kube-proxy    │  └─ kube-proxy                           │ │
│  │                                                              │ │
│  └──────────────────────────────────────────────────────────────┘ │
│                                                                     │
│  AWS EFS (Shared Filesystem) → PersistentVolumes                   │
│  Stable public IP on kube-1 → Entry point (DNS + HTTPS)            │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘

                     Internet (sslip.io DNS)
                              ↑
                      HTTPS on kube-1:443
```

---

## Couche 1: Ingress & Exposition HTTPS

```
                    External Users
                    (HTTPS sslip.io)
                           ↓
        ┌─────────────────────────────────────┐
        │  kube-1 (Public IP):443 & :80       │
        │  NodePort Service (type: NodePort)  │
        └──────────────┬──────────────────────┘
                       ↓
        ┌──────────────────────────────────────┐
        │    Traefik Ingress Controller       │
        │  Namespace: kube-system              │
        │  • Auto-reload config from K8s      │
        │  • Middleware support (auth, etc)   │
        │  • Built-in service discovery       │
        │  Resource: 300m CPU, 256Mi RAM       │
        └──────────────┬──────────────────────┘
                       ↓
        ┌──────────────────────────────────────┐
        │    cert-manager + Let's Encrypt     │
        │  Namespace: cert-manager             │
        │  • Auto-issue TLS certificates      │
        │  • Auto-renew before expiration      │
        │  • Certificate as Secret in etcd     │
        │  Resource: 100m CPU, 128Mi RAM       │
        └──────────────┬──────────────────────┘
                       ↓
           Services de tous les namespaces
           (Ingress routes → ClusterIP services)
```

---

## Couche 2: Authentification & Sécurité

```
┌────────────────────────────────────────────────────────────────┐
│  Keycloak (Identity Provider - OIDC/OAuth2)                   │
│  Namespace: infrastructure                                     │
│                                                                │
│  • Deployment: 1 pod + PostgreSQL backend                    │
│  • Service: keycloak-service (ClusterIP)                     │
│  • Ingress: keycloak.kube-1-ip.sslip.io                      │
│  • Database: external (or in-cluster PostgreSQL)            │
│  • Resource: 500m CPU, 512Mi RAM                             │
│                                                                │
│  Authentification flow:                                       │
│  User → Traefik Ingress → Keycloak OAuth2 Proxy → Service   │
└────────────────┬─────────────────────────────────────────────┘
                 │
     ┌───────────┼───────────┬──────────┬──────────┐
     ↓           ↓           ↓          ↓          ↓
  kubectl    Kubernetes  Grafana    Headlamp    ArgoCD
  (OIDC)      API        (OIDC)     (OIDC)      (OIDC)
             (via auth   proxy)
             webhook)

┌────────────────────────────────────────────────────────────────┐
│  ValidatingAdmissionPolicy (CEL-based)                         │
│  Namespace: kube-system                                        │
│                                                                │
│  Policies:                                                      │
│  1. Resource Limits Required                                  │
│     ├─ CPU request: min 50m, max 2000m                       │
│     └─ Memory request: min 64Mi, max 2Gi                     │
│                                                                │
│  2. Mandatory Labels                                          │
│     ├─ app: application name                                 │
│     ├─ environment: {dev, staging, prod}                     │
│     └─ team: responsible team                                │
│                                                                │
│  3. Image Registry Whitelist                                  │
│     ├─ private-registry.example.com                          │
│     └─ docker.io (for base images only)                      │
│                                                                │
│  4. No Privileged Pods                                        │
│     └─ SecurityContext.privileged = false                    │
└────────────────────────────────────────────────────────────────┘

┌────────────────────────────────────────────────────────────────┐
│  External Secrets Operator                                     │
│  Namespace: external-secrets                                   │
│                                                                │
│  Integration Backend: AWS Secrets Manager (or HashiCorp Vault)│
│                                                                │
│  Flow:                                                          │
│  1. SecretStore (credentials pour backend)                   │
│  2. ExternalSecret (template de secret K8s)                  │
│  3. Operator récupère secret du backend                       │
│  4. Crée Secret dans K8s (chiffré en etcd)                   │
│                                                                │
│  Secrets gérées:                                              │
│  • Database passwords                                         │
│  • API keys & tokens                                          │
│  • Private registry credentials                               │
│  Resource: 100m CPU, 128Mi RAM                                │
└────────────────────────────────────────────────────────────────┘
```

---

## Couche 3: Monitoring & Logging

### Monitoring Stack: kube-prometheus

```
┌────────────────────────────────────────────────────────────────┐
│  kube-prometheus Stack (Namespace: monitoring)                │
│                                                                │
│  Components:                                                   │
│  • Prometheus: scrape & store metrics                         │
│  • AlertManager: alerting & routing                           │
│  • Grafana: visualization                                     │
│  • prometheus-operator: manage Prometheus via CRDs            │
│                                                                │
│  Total Resources: 800m CPU, 1.5Gi RAM                         │
└────────────────────────────────────────────────────────────────┘

Metrics Collection:
┌─────────────────────────────────────────────────────────────┐
│ • kubelet metrics (each node)                               │
│   ├─ CPU, memory, disk usage                                │
│   ├─ Pod creation/deletion rates                            │
│   └─ Volume I/O                                             │
│                                                              │
│ • API Server metrics                                        │
│   ├─ Request latency & throughput                           │
│   ├─ Authentication failures                                │
│   └─ Resource version changes                               │
│                                                              │
│ • Etcd metrics                                              │
│   ├─ Replication lag                                        │
│   └─ Database size                                          │
│                                                              │
│ • Application metrics (via Prometheus ServiceMonitor)       │
│   └─ Custom endpoints on apps (e.g., /metrics)              │
│                                                              │
│ • Node Exporter metrics                                     │
│   ├─ System load, CPU, memory                               │
│   ├─ Disk usage & I/O                                       │
│   └─ Network traffic                                        │
└─────────────────────────────────────────────────────────────┘
                           ↓
                    ┌─────────────────┐
                    │   Prometheus    │
                    │  (Time-series   │
                    │   database)     │
                    │                 │
                    │ Storage: EFS    │
                    │ (/data/prom)    │
                    └────────┬────────┘
                             ↓
        ┌────────────────────┴────────────────────┐
        ↓                                         ↓
   ┌──────────────┐                      ┌──────────────────┐
   │ AlertManager │                      │     Grafana      │
   │              │                      │                  │
   │ Routes:      │                      │ Dashboards:      │
   │ • Slack      │                      │ • Node Health    │
   │ • PagerDuty  │                      │ • Pod Resource   │
   │ • Email      │                      │ • API Latency    │
   │              │                      │                  │
   │ Rules:       │                      │ OIDC Login       │
   │ • High CPU   │                      │ (via Keycloak)   │
   │ • Low Mem    │                      │                  │
   │ • Down Node  │                      │ Port: 3000       │
   └──────────────┘                      │ Ingress: grafana │
                                         │ .kube-1.sslip.io│
                                         └──────────────────┘
```

### Logging Stack: Loki + Promtail

```
┌────────────────────────────────────────────────────────────────┐
│  Loki (Log Aggregator) - Namespace: monitoring                │
│                                                                │
│  • Receive logs from Promtail                                │
│  • Index logs by labels (namespace, pod, container, etc)     │
│  • Query language: LogQL (similar to PromQL)                 │
│  • Storage: EFS (/data/loki)                                 │
│  • Retention: 30 days (configurable)                         │
│  Resource: 300m CPU, 512Mi RAM                               │
└────────────────────────────────────────────────────────────────┘

┌────────────────────────────────────────────────────────────────┐
│  Promtail (Log Shipper) - Namespace: monitoring               │
│  DaemonSet (one pod per node)                                 │
│                                                                │
│  Collects:                                                     │
│  • kubelet logs (/var/log/pods)                              │
│  • Container stdout/stderr (via CRI)                         │
│  • System logs (/var/log/syslog)                             │
│                                                                │
│  Labels:                                                       │
│  • namespace, pod, container names                            │
│  • node name                                                  │
│  • custom labels from pod annotations                         │
│  Resource (per node): 50m CPU, 96Mi RAM                      │
└────────────────────────────────────────────────────────────────┘
                           ↓
                      ┌──────────┐
                      │  Loki    │
                      │ (Storage)│
                      │  EFS     │
                      └────┬─────┘
                           ↓
        ┌────────────────────┴──────────────────┐
        ↓                                       ↓
    Grafana                              CLI/API queries
    (via Loki datasource)                logcli tool
    Explore logs interface
```

---

## Couche 4: GitOps Infrastructure

```
┌─────────────────────────────────────────────────────────────┐
│  Git Repository (GitHub/GitLab)                             │
│  infrastructure/ branch                                     │
│                                                              │
│  Structure:                                                  │
│  ├─ kustomize/                                              │
│  │  ├─ base/                                                │
│  │  │  ├─ namespace.yaml                                   │
│  │  │  ├─ traefik/                                         │
│  │  │  ├─ keycloak/                                        │
│  │  │  ├─ external-secrets/                                │
│  │  │  ├─ prometheus/                                      │
│  │  │  ├─ grafana/                                         │
│  │  │  ├─ headlamp/                                        │
│  │  │  └─ argocd/                                          │
│  │  │                                                       │
│  │  └─ overlays/prod/                                      │
│  │     └─ kustomization.yaml                               │
│  │                                                          │
│  ├─ ansible/                                               │
│  │  └─ playbooks/                                          │
│  │     ├─ cluster-init.yml                                │
│  │     ├─ prerequisites.yml                                │
│  │     └─ bootstrap-argocd.yml                            │
│  │                                                          │
│  └─ docs/                                                  │
│     └─ PROVISIONING.md                                    │
└──────────────────┬──────────────────────────────────────┘
                   │
    ┌──────────────┼──────────────┐
    │              │              │
  Polling      Webhook      Manual sync
    │              │              │
    └──────────────┴──────────────┘
                   ↓
        ┌──────────────────────┐
        │     ArgoCD Server    │
        │  Namespace: argocd   │
        │                      │
        │ • Watch Git repo     │
        │ • Compare desired    │
        │   vs actual state    │
        │ • Reconcile diffs    │
        │                      │
        │ Resource: 400m CPU   │
        │ 512Mi RAM            │
        │                      │
        │ UI: argocd.kube-1    │
        │ .sslip.io            │
        │ (OIDC login via      │
        │  Keycloak)           │
        └──────────────┬───────┘
                       ↓
                 Apply to Cluster
             (kubectl apply -k .)
                       ↓
         Infrastructure pods start
            (Traefik, Keycloak, etc)
```

---

## Couche 5: Application Deployment

```
┌────────────────────────────────────────────────────────────────┐
│  Private Container Registry                                   │
│  (ECR, Harbor, or similar)                                    │
│                                                                │
│  Images:                                                       │
│  • private-registry/myapp:v1.0.0 (application)              │
│  • private-registry/myapp-init:v1.0.0 (init container)      │
│                                                                │
│  Access: ImagePullSecret (from External Secrets)             │
└────────────────┬─────────────────────────────────────────────┘
                 │
┌────────────────────────────────────────────────────────────────┐
│  Git Repository - application/ branch                          │
│                                                                │
│  ├─ helm/                                                      │
│  │  └─ myapp/                  (Custom Helm chart)           │
│  │     ├─ Chart.yaml                                         │
│  │     ├─ values.yaml          (defaults)                    │
│  │     └─ templates/                                         │
│  │        ├─ deployment.yaml                                 │
│  │        ├─ service.yaml                                    │
│  │        ├─ ingress.yaml                                    │
│  │        ├─ hpa.yaml          (HorizontalPodAutoscaler)    │
│  │        └─ pdb.yaml          (PodDisruptionBudget)        │
│  │                                                             │
│  ├─ kustomize/                                               │
│  │  ├─ base/                                                 │
│  │  │  └─ kustomization.yaml   (references helm chart)      │
│  │  │                                                         │
│  │  └─ overlays/                                             │
│  │     ├─ dev/                 (looser limits, 1 replica)   │
│  │     ├─ staging/             (moderate, 2 replicas)       │
│  │     └─ prod/                (strict, 3 replicas)         │
│  │                                                             │
│  └─ docs/                                                     │
│     └─ DEPLOYMENT.md                                         │
└────────────────┬─────────────────────────────────────────────┘
                 │
        ┌────────┴────────┐
        ↓                 ↓
   Helm Chart        Kustomize
   application       (overlay)
        │                 │
        └────────┬────────┘
                 ↓
        ┌─────────────────────────┐
        │   ArgoCD App Resource   │
        │ (continuous deployment) │
        │                         │
        │ • Sync policy: auto    │
        │ • Prune: enabled       │
        │ • Self-heal: enabled   │
        └────────────┬────────────┘
                     ↓
        ┌─────────────────────────────────────────┐
        │    Namespace: application                │
        │                                         │
        │  App Pods (Deployment):                 │
        │  ┌─────────────────────────────────┐   │
        │  │ Pod-1 (app:v1.0.0) - kube-2    │   │
        │  │ • Replicas: 3                  │   │
        │  │ • Requests: 200m CPU, 256Mi    │   │
        │  │ • Limits: 500m CPU, 512Mi      │   │
        │  │ • Readiness: /health (HTTP)    │   │
        │  │ • Liveness: /ping (HTTP)       │   │
        │  │ • Affinity: pod anti-affinity  │   │
        │  │   (different nodes)             │   │
        │  └─────────────────────────────────┘   │
        │                                         │
        │  ┌─────────────────────────────────┐   │
        │  │ Pod-2 (app:v1.0.0) - kube-3    │   │
        │  │ (identical to Pod-1)            │   │
        │  └─────────────────────────────────┘   │
        │                                         │
        │  ┌─────────────────────────────────┐   │
        │  │ Pod-3 (app:v1.0.0) - kube-1    │   │
        │  │ (identical to Pod-1)            │   │
        │  └─────────────────────────────────┘   │
        │                                         │
        │  Service: app-service (ClusterIP:8080) │
        │  → Load-balance across 3 pods          │
        │                                         │
        │  Ingress: app.kube-1-ip.sslip.io       │
        │  → Traefik routes HTTP/HTTPS           │
        └─────────────────────────────────────────┘

Database (StatefulSet or Deployment):
┌─────────────────────────────────────────┐
│  PostgreSQL/MySQL Pod - kube-2           │
│                                         │
│  • Image: postgres:15 (official)        │
│  • Requests: 250m CPU, 512Mi RAM        │
│  • Limits: 1000m CPU, 1Gi RAM           │
│  • Volume: PersistentVolumeClaim        │
│  • Size: 10Gi (EFS-backed)              │
│  • Service: db-service (ClusterIP)      │
│  • No direct ingress (only from app)    │
│                                         │
│  ┌─ PersistentVolumeClaim               │
│  └─ PersistentVolume (EFS)              │
│     └─ /data/database (EFS mount)       │
└─────────────────────────────────────────┘

CronJobs (Scheduled Tasks):
┌─────────────────────────────────────────┐
│  Backup Job (Daily 2:00 AM UTC)         │
│  $ pg_dump | gzip → /data/backups/      │
│  Retention: 30 days                     │
│                                         │
│  Maintenance Job (Weekly Sunday 3:00)   │
│  $ VACUUM, ANALYZE                      │
│  $ Check database integrity             │
└─────────────────────────────────────────┘
```

---

## Flux de Déploiement (Progressive)

```
Developer commits to Git (app/ branch)
          ↓
      main: app:v2.0.0 (new version)
          ↓
  ArgoCD detects change (polling or webhook)
          ↓
  Git sync: app-argocd-application
          ↓
  Helm template + Kustomize overlay
          ↓
  Generate new Deployment manifest (replicas: 3)
          ↓
  kubectl apply deployment (v2.0.0)
          ↓
  Kubernetes ReplicaSet controller creates new pods
          ↓
  ┌────────────────────────────────────────┐
  │ Pod-1 (v1.0.0) READY                  │
  │ Pod-2 (v1.0.0) READY                  │
  │ Pod-3 (v1.0.0) READY ← old version    │
  │ Pod-4 (v2.0.0) NOT READY yet          │
  │ Pod-5 (v2.0.0) NOT READY yet          │
  │ Pod-6 (v2.0.0) NOT READY yet          │
  └────────────────────────────────────────┘
          ↓
  Service only routes to READY pods (v1.0.0 only)
          ↓
  Pod-4 readiness probe succeeds (healthy)
          ↓
  ┌────────────────────────────────────────┐
  │ Pod-1 (v1.0.0) READY  ← traffic        │
  │ Pod-2 (v1.0.0) READY  ← traffic        │
  │ Pod-3 (v1.0.0) READY  ← traffic        │
  │ Pod-4 (v2.0.0) READY  ← traffic ADDED  │
  │ Pod-5 (v2.0.0) READY                  │
  │ Pod-6 (v2.0.0) NOT READY              │
  └────────────────────────────────────────┘
          ↓
  [continue for Pod-5, Pod-6...]
          ↓
  All v2.0.0 pods READY and receiving traffic
          ↓
  maxUnavailable: 1 ensures at least 2 pods always ready
          ↓
  Old v1.0.0 pods marked for termination
  (after connection draining ~30s)
          ↓
  ┌────────────────────────────────────────┐
  │ Pod-4 (v2.0.0) READY  ← traffic        │
  │ Pod-5 (v2.0.0) READY  ← traffic        │
  │ Pod-6 (v2.0.0) READY  ← traffic        │
  └────────────────────────────────────────┘
          ↓
  ✅ Deployment complete - ZERO DOWNTIME
```

### Fault Scenario (Rollback)

```
Developer commits bad version (app:v2.0.0-bad)
          ↓
  Readiness probe: fails (500 Internal Server Error)
          ↓
  Pod never becomes READY
          ↓
  Service doesn't route traffic to it
          ↓
  Old v1.0.0 pods continue serving 100% traffic
          ↓
  Deployment status: "Progressing" (stuck)
  ArgoCD status: "OutOfSync" (waiting for fix)
          ↓
  Developer fixed code, push v2.0.0-fixed
          ↓
  OR manual rollback: git revert && push
          ↓
  ✅ Application automatically recovers (no manual intervention)
```

---

## Namespaces & RBAC

```
Namespaces:
├── kube-system (core K8s)
├── kube-public
├── default
└── infrastructure
│   ├── traefik (Ingress Controller)
│   ├── cert-manager (TLS automation)
│   ├── keycloak (OIDC Provider)
│   ├── external-secrets (Secrets integration)
│   ├── monitoring (Prometheus, Grafana, Loki)
│   └── argocd (GitOps operator)
│
└── application
    ├── app (application workloads)
    ├── database (PostgreSQL/MySQL)
    └── jobs (CronJobs)

RBAC:
• App developers: read app namespace only
• Admins: full cluster access
• Keycloak: read/write to keycloak namespace
• ArgoCD: read all, write to application namespace
• Prometheus: read metrics from all namespaces
```

---

## Storage Architecture (EFS)

```
AWS EFS Filesystem
│
├─ /data/prometheus/
│  └─ TSDB blocks (30 days retention)
│
├─ /data/loki/
│  ├─ index/ (log labels)
│  └─ chunks/ (log data)
│
├─ /data/database/
│  └─ PostgreSQL pgdata (primary storage)
│
└─ /data/backups/
   ├─ daily-backup-2024-10-02.sql.gz
   ├─ daily-backup-2024-10-01.sql.gz
   └─ ... (30 days)

Mounted on all nodes:
kube-1:/mnt/efs → /data
kube-2:/mnt/efs → /data
kube-3:/mnt/efs → /data

Persistent Volumes (K8s):
├── pv-prometheus (100Gi)
├── pv-loki (50Gi)
├── pv-database (20Gi)
└── pv-backups (10Gi)

Persistent Volume Claims (applications consume these)
```

---

## Dépendances de Déploiement

```
Phase 1 (Weeks 1-2):
  Jalon 1: Infrastructure Ansible → 3 nodes + EFS
    ↓
  Jalon 2: Traefik + cert-manager
    ↓
  Jalon 3: Keycloak + External Secrets + Policies

Phase 2 (Weeks 3-4):
  Jalon 4: kube-prometheus + Grafana + Headlamp
    ↓
  Jalon 5: ArgoCD + bootstrap infrastructure

Phase 3 (Weeks 5-6):
  Jalon 6: Application Helm chart + Database
    ↓
  Deploy app via ArgoCD (GitOps)
    ↓
  Verify health & progressive deployment
```

---

## Schéma de Réplication (HA)

```
App Replicas: 3 (pod anti-affinity)

     ┌──────────────┐
     │  Ingress     │
     │  (Traefik)   │
     └──────┬───────┘
            │
    ┌───────┼───────┐
    │       │       │
    ↓       ↓       ↓
  App-1   App-2   App-3
  kube-2  kube-3  kube-1
  Zone A  Zone B  Zone C

Service selector routes to all 3 pods
If any pod dies, 2 still serving
If any node dies, pods reschedule to other nodes
Database is single pod (but persistent via EFS)

RTO (Recovery Time Objective): ~10 seconds (pod restart)
RPO (Recovery Point Objective): 0 (data on EFS)
```

---

## Resource Summary

```
Total cluster resource allocation:

Infrastructure (requests):
├── Traefik: 300m CPU, 256Mi RAM
├── cert-manager: 100m CPU, 128Mi RAM
├── Keycloak: 500m CPU, 512Mi RAM
├── External Secrets: 100m CPU, 128Mi RAM
├── Prometheus: 500m CPU, 768Mi RAM
├── Grafana: 200m CPU, 256Mi RAM
├── Loki: 300m CPU, 512Mi RAM
├── Promtail (×3 nodes): 150m CPU, 288Mi RAM
├── Headlamp: 100m CPU, 128Mi RAM
└── ArgoCD: 400m CPU, 512Mi RAM
   ──────────────────────────────
   Total: ~2.65 CPU, 4.5Gi RAM

Application (example):
├── App pods (×3): 600m CPU, 768Mi RAM
└── Database: 250m CPU, 512Mi RAM
   ──────────────────────────────
   Total: ~0.85 CPU, 1.3Gi RAM

TOTAL: ~3.5 CPU, 5.8Gi RAM (comfortable for AWS t3.xlarge instances)
```

---

**Architecture prête à implémenter!** 🚀
