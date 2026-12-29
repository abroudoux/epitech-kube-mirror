# 🚀 KUBE - Jalons de Déploiement

Décomposition du projet Kubernetes en phases avec briques techniques et fonctionnelles.

**Duration:** 6 weeks | **Milestones:** 6 | **Phases:** 3

---

## Phase 1: Fondations & Sécurité (Semaines 1-3)

### Jalon 1️⃣: Infrastructure & Provisioning

**Objectif:** Déployer un cluster Kubernetes reproductible avec Ansible

**Briques techniques:**
- Playbooks Ansible pour provisioning du cluster
- Configuration des 3 nœuds (1 control plane + 2 workers)
- Installation et configuration kubelet/kubeadm
- Montage EFS pour persistent storage
- Configuration réseau (NodePort, résolution DNS via sslip.io)

**Stack:** `Ansible`, `Kubernetes`, `AWS`, `EFS`

**Livrables:**
- ✅ Repository Git avec playbooks Ansible
- ✅ Cluster Kubernetes fonctionnel et reproductible
- ✅ Documentation du provisioning
- ✅ EFS monté sur tous les nœuds

**Dépendances:** Aucune

---

### Jalon 2️⃣: Ingress & Exposition HTTPS

**Objectif:** Exposer les services en HTTPS avec certificats automatiques

**Briques techniques:**
- Déploiement Nginx Ingress Controller ou Traefik
- Configuration HTTPS avec cert-manager & Let's Encrypt
- Gestion automatique des certificats TLS
- Routing DNS via sslip.io/nip.io
- Services d'exposition en NodePort

**Stack:** `Nginx/Traefik`, `cert-manager`, `Let's Encrypt`, `TLS/HTTPS`

**Livrables:**
- ✅ Ingress controller déployé et fonctionnel
- ✅ Certificats HTTPS automatiquement gérés
- ✅ Services accessibles via HTTPS
- ✅ Manifests Kustomize pour l'Ingress

**Dépendances:** Jalon 1 ✓

---

### Jalon 3️⃣: Sécurité & Authentification OIDC

**Objectif:** Sécuriser l'accès cluster avec OIDC et policies

**Briques techniques:**
- Déploiement d'un Identity Provider (Keycloak/Dex)
- Configuration OIDC pour Kubernetes API
- ValidatingAdmissionPolicy (CEL-based)
  - Enforcer les resource limits
  - Valider les labels obligatoires
  - Contrôler les registries autorisées
- Gestion des Secrets (Sealed Secrets ou External Secrets)
- ConfigMaps pour configuration non-sensible
- Resource quotas & Limits

**Stack:** `Keycloak/Dex`, `OIDC`, `Sealed Secrets`, `Admission Policy`

**Livrables:**
- ✅ Identity Provider déployé en cluster
- ✅ OIDC intégré avec l'API Kubernetes
- ✅ Admission policy validant les ressources
- ✅ Labels standardisés sur toutes les ressources
- ✅ Secrets chiffrés (pas de plaintext en Git)

**Dépendances:** Jalon 1-2 ✓

---

## Phase 2: Observabilité & GitOps (Semaines 3-4)

### Jalon 4️⃣: Monitoring & Logging

**Objectif:** Mettre en place l'observabilité complète du cluster

**Briques techniques:**
- Stack Monitoring: kube-prometheus ou VictoriaMetrics
- Stack Logging: Loki + Promtail
- Dashboard Kubernetes: kubernetes-dashboard ou Headlamp
- Grafana pour visualisation (avec intégration OIDC)
- Alertes Prometheus
- Persistent storage pour les métriques & logs

**Stack:** `kube-prometheus`, `Loki`, `Grafana`, `Headlamp`

**Livrables:**
- ✅ Dashboard Kubernetes accessible avec OIDC
- ✅ Prometheus collectant les métriques cluster & apps
- ✅ Grafana avec dashboards préconfigurés
- ✅ Loki collectant et indexant les logs
- ✅ Alertes pour anomalies système

**Dépendances:** Jalon 1-3 ✓

---

### Jalon 5️⃣: GitOps Infrastructure

**Objectif:** Gérer toute l'infrastructure de manière déclarative via Git

**Briques techniques:**
- Repository Git pour composants infrastructure
- Kustomize pour templating et overlays
- Déploiement ArgoCD ou FluxCD
- Configuration OIDC pour ArgoCD/FluxCD
- Sync automatique des manifests Git → Cluster
- Health checks et status reporting

**Stack:** `Kustomize`, `ArgoCD/FluxCD`, `GitOps`, `Git`

**Livrables:**
- ✅ Repository infrastructure avec structure Kustomize
- ✅ ArgoCD/FluxCD déployé et synchronisé
- ✅ Tous les composants infrastructure gérés par GitOps
- ✅ Documentation du flux de déploiement
- ✅ Possibilité de redemander l'infra depuis Git

**Dépendances:** Jalon 1-4 ✓

---

## Phase 3: Application (Semaines 5-6)

### Jalon 6️⃣: Application & Best Practices

**Objectif:** Déployer l'application convertie avec haute disponibilité et déploiement progressif

**Briques techniques:**
- Conversion docker-compose → Helm chart
- Helm chart database officiel (PostgreSQL/MySQL)
- Repository Git pour l'application (scope séparé)
- Kustomize overlays pour app (dev/prod)
- Persistent storage pour database (EFS)
- Multi-replicas avec affinity rules (différents nœuds)
- Resource requests/limits sur CPU et RAM
- Private registry avec authentification
- CronJob pour tâche opérationnelle (backup, maintenance)
- Readiness/Liveness probes
- Rolling deployment strategy (zero-downtime)

**Stack:** `Helm`, `Docker`, `Private Registry`, `CronJob`, `Probes`

**Livrables:**
- ✅ Helm chart pour l'application
- ✅ Database persistant (données survivent aux redémarrages)
- ✅ Application déployée via GitOps
- ✅ High availability (replicas sur nœuds différents)
- ✅ Déploiement progressif sans downtime
- ✅ Images publiées en private registry
- ✅ CronJob pour maintenance
- ✅ Health checks et auto-recovery

**Dépendances:** Jalon 1-5 ✓

---

## 📅 Timeline

```
Semaine 1-2 : Jalon 1 (Infra) + Jalon 2 (Ingress)
Semaine 2-3 : Jalon 3 (Sécurité)
Semaine 3-4 : Jalon 4 (Monitoring) + Jalon 5 (GitOps)
Semaine 5-6 : Jalon 6 (Application)
```

---

## 🔧 Stack Technique

### Composants Obligatoires
- **Provisioning:** Ansible
- **Authentification:** OIDC (via dex)
- **Policies:** ValidatingAdmissionPolicy (CEL-based)
- **HTTPS:** cert-manager + Let's Encrypt
- **Registry:** Private authenticated registry

### Composants à Choisir & Justifier
- **Ingress:** Nginx Ingress ou Traefik
- **Monitoring:** kube-prometheus ou VictoriaMetrics
- **Logging:** Loki
- **Dashboard:** kubernetes-dashboard ou Headlamp
- **GitOps Operator:** ArgoCD ou FluxCD
- **Identity Provider:** Keycloak ou Dex
- **Secrets Management:** Sealed Secrets ou External Secrets

---

## ⭐ Bonus & Optimisations

- [ ] Multi-tenancy avec kube-rbac-proxy
- [ ] Fine-grained RBAC pour accès Kubernetes
- [ ] Network policies pour segmentation réseau
- [ ] Lightweight Docker images
- [ ] Zero-downtime deployment (requêtes HTTP pendant déploiement)
- [ ] Documentation du cluster upgrade process
- [ ] Évaluation de la sécurité des Helm artifacts
- [ ] Kube-rbac-proxy pour Prometheus/Loki

---

## 🏗️ Structure Repository

```
kube-project/
├── infrastructure/          # Repository GitOps pour l'infra
│   ├── ansible/
│   │   └── playbooks/
│   ├── kustomize/
│   │   ├── base/
│   │   └── overlays/
│   └── README.md
│
└── application/             # Repository GitOps pour l'app
    ├── helm/
    │   └── app-chart/
    ├── kustomize/
    │   ├── base/
    │   └── overlays/
    └── README.md
```

---

## 🎯 Critères de Succès par Jalon

### Jalon 1: Infrastructure
- [ ] Cluster reproductible avec Ansible
- [ ] 3 nœuds opérationnels
- [ ] EFS accessible depuis tous les nœuds

### Jalon 2: Ingress
- [ ] Services accessibles via HTTPS
- [ ] Certificats auto-renouvelés

### Jalon 3: Sécurité
- [ ] OIDC fonctionne pour l'API K8s
- [ ] Admission policy valide les ressources
- [ ] Pas de secrets en plaintext en Git

### Jalon 4: Monitoring
- [ ] Dashboards Grafana fonctionnels
- [ ] Logs centralisés en Loki
- [ ] Alertes configurées

### Jalon 5: GitOps
- [ ] Tous les manifests en Git
- [ ] Sync automatique fonctionnel
- [ ] Redemande d'infra fonctionne

### Jalon 6: Application
- [ ] App accessible en HTTPS
- [ ] Déploiement progressif sans downtime
- [ ] Database persistant
- [ ] Rollback automatique en cas de faute

---

## 🛡️ Démonstration Finale

La démonstration doit couvrir:

1. **Provisioning:** Nouvelle instance du cluster avec Ansible
2. **Application:** Déploiement d'une nouvelle version via Git
3. **Progressive:** L'app reste disponible pendant le déploiement
4. **Faulty Version:** Une version avec erreur ne prend pas le trafic
5. **Security:** OIDC, HTTPS et admission policy en action

---

## 🔧 Choix Techniques à Décider

### #1️⃣ Ingress Controller

**Nginx Ingress**
- Lightweight, standard de l'industrie
- Configuration via annotations simple
- Large community, nombreux tutoriels
- Resource usage: ~200m CPU, 256Mi RAM

**Traefik**
- Modern, conçu pour Kubernetes natif
- Auto-reload des configurations
- Built-in middleware (auth, rate limiting)
- Meilleure intégration avec cert-manager

**➜ Choix:** `[ ] Nginx  [ ] Traefik`

---

### #2️⃣ Identity Provider (OIDC)

**Keycloak**
- Full-featured IAM platform
- Support LDAP/AD/OAuth/SAML
- Interface admin complète
- Resource usage: ~500m CPU, 512Mi RAM
- Plus lourd mais plus puissant

**Dex**
- Lightweight, federation-first
- Excellent pour OIDC uniquement
- Facile à configurer
- Resource usage: ~50m CPU, 64Mi RAM
- Minimaliste mais suffisant pour lab

**➜ Choix:** `[ ] Keycloak  [ ] Dex`

---

### #3️⃣ Secrets Management

**Sealed Secrets**
- K8s-native, sealing key stocké dans le cluster
- Chiffrement asymétrique
- Simple à mettre en place
- Clé de déchiffrement = secret du cluster

**External Secrets**
- Integration avec vaults externes (Vault, AWS Secrets Manager)
- Meilleure séparation secret/cluster
- Plus complexe à configurer
- Recommandé pour prod multi-cluster

**➜ Choix:** `[ ] Sealed Secrets  [ ] External Secrets`

---

### #4️⃣ Monitoring Stack

**kube-prometheus**
- Stack complète: Prometheus + AlertManager + Grafana
- Pré-configuré avec rules d'alerte standard
- Dashboards Grafana inclus
- Resource usage: ~800m CPU, 1.5Gi RAM
- Bien documenté, support communautaire fort

**VictoriaMetrics**
- Prometheus-compatible mais plus performant
- Meilleure compression, moins d'I/O
- Ingestion plus rapide
- Resource usage: ~300m CPU, 512Mi RAM
- Plus récent, moins de tutoriels

**➜ Choix:** `[ ] kube-prometheus  [ ] VictoriaMetrics`

---

### #5️⃣ Kubernetes Dashboard

**kubernetes-dashboard**
- Dashboard officiel du projet Kubernetes
- Interface complète et mature
- RBAC bien intégré
- Interface légèrement datée
- Resource usage: ~100m CPU, 128Mi RAM

**Headlamp**
- Interface moderne et épurée
- Développé par Kinvolk (AWS)
- Plus léger et responsive
- Moins de features que dashboard
- Resource usage: ~50m CPU, 64Mi RAM

**➜ Choix:** `[ ] kubernetes-dashboard  [ ] Headlamp`

---

### #6️⃣ GitOps Operator

**ArgoCD**
- UI web puissante et intuitive
- Application management très complète
- Excellent support OIDC
- Sync status détaillé et visualisé
- Resource usage: ~400m CPU, 512Mi RAM
- Plus adopté dans l'industrie

**FluxCD**
- Déclaratif, configuration en Git uniquement
- Event-based, pas de polling constant
- Plus léger et minimaliste
- Moins d'UI, plus de CLI
- Resource usage: ~200m CPU, 256Mi RAM
- Trend ascendant, CNCF graduation

**➜ Choix:** `[ ] ArgoCD  [ ] FluxCD`

---

## 📋 Recommandations par Profil

### Profil: Simplicité Maximale
```
✅ Nginx Ingress
✅ Dex
✅ Sealed Secrets
✅ kube-prometheus
✅ Headlamp
✅ ArgoCD (UI friendly)
→ Resource usage: ~2.5Gi RAM, ~1.5 CPU
```

### Profil: Performance & Légèreté
```
✅ Traefik
✅ Dex
✅ Sealed Secrets
✅ VictoriaMetrics
✅ Headlamp
✅ FluxCD
→ Resource usage: ~1.5Gi RAM, ~0.8 CPU
```

### Profil: Enterprise & Fonctionnalités
```
✅ Traefik
✅ Keycloak
✅ External Secrets
✅ kube-prometheus
✅ kubernetes-dashboard
✅ ArgoCD
→ Resource usage: ~4Gi RAM, ~2 CPU
```

---

**À vous de décider! Mettez à jour le fichier avec vos choix ou dites-moi ce que vous préférez.** 🚀
