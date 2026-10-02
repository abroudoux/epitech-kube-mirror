# INDEX COMPLET : Kubernetes Theory & Deep Dive

## 📍 Navigation Rapide

- **Je suis débutant** → Commencez par [FONDAMENTAUX](#-cours-fondamentaux)
- **Je veux comprendre une notion spécifique** → Utilisez [INDEX PAR SUJET](#-index-par-sujet)
- **Je prépare mon projet** → Allez à [GUIDE PAR MILESTONE](#-guide-par-milestone)
- **J'ai une question spécifique** → Consultez [FAQ & RÉPONSES](#-faq--réponses)
- **Je veux un plan d'étude** → Lisez [PLAN D'ÉTUDES](#-plan-détudes-global)

---

## 🎓 COURS FONDAMENTAUX

Ordre de lecture recommandé pour apprendre Kubernetes de zéro.

### 1. **README.md** ← **COMMENCEZ ICI**
- Table des matières complète
- Comment utiliser ce cours
- Concepts clés à retenir
- Connections entre fichiers

### 2. **01-ARCHITECTURE-GLOBALE.md**
**Durée** : 15-20 min | **Difficulté** : Facile

Réponse aux questions :
- Worker nodes = data-plane ?
- Master vs Worker vs Control Plane ?
- Composition de chaque nœud

Sujets :
- Architecture générale
- Nœuds et leurs composants
- Control Plane vs Data-Plane
- Haute disponibilité du Control Plane

### 3. **02-ETCD-ET-RAFT.md**
**Durée** : 20-25 min | **Difficulté** : Moyen

Réponse aux questions :
- C'est quoi etcd en détail ?
- Parle-moi de Raft

Sujets :
- etcd comme base de données
- Raft et consensus
- Leader election
- Tolérance aux pannes
- Snapshots

### 4. **03-RBAC-ET-ADMISSION.md**
**Durée** : 20-25 min | **Difficulté** : Moyen

Réponse aux questions :
- RBAC en détail ?
- Je peux contrôler les admission controllers ?
- ServiceAccounts ?

Sujets :
- Authentification vs Autorisation
- Roles, RoleBindings, ClusterRoles
- Verbes RBAC
- Admission Controllers (validating/mutating)
- Webhooks personnalisés

### 5. **04-OBJETS-K8S-ET-CONTROLLERS.md**
**Durée** : 25-30 min | **Difficulté** : Moyen

Réponse aux questions :
- Qu'est-ce qu'un objet K8s ?
- ReplicaSet ?
- Controllers ?
- Un controller par objet ?

Sujets :
- Structure universelle des objets
- Hiérarchie (Deployment → ReplicaSet → Pod)
- Boucle de réconciliation
- Liste des controllers
- Objets importants (Service, ConfigMap, Secret)

### 6. **05-ETAT-SYSTEME-ET-SCHEDULER.md**
**Durée** : 20-25 min | **Difficulté** : Moyen-Haut

Réponse aux questions :
- L'état réel est stocké où ?
- C'est le scheduler qui lit l'état ?
- Cascade complète kubectl apply

Sujets :
- Où l'état est stocké (distribué)
- Watches et événements
- Scheduler en détail
- Voyage complet d'une requête
- Décalage temporel etcd/réalité

### 7. **06-ECOSYSTEME-K8S.md**
**Durée** : 30-35 min | **Difficulté** : Moyen

Réponse aux questions :
- Différentes distributions ?
- Leurs différences ?
- K3s et K0s ?
- Éléments manquants ?

Sujets :
- Distributions (Vanilla, K3s, K0s, EKS, GKE, AKS, OpenShift)
- Éléments manquants (Storage, Ingress, Service Mesh, etc.)
- Stack complète
- Comparaison distributions
- Recommandation pour votre contexte

### 8. **07-INFRASTRUCTURE-SOUS-K8S.md**
**Durée** : 25-30 min | **Difficulté** : Moyen

Réponse à la question :
- Si Docker ou Linux est nécessaire, c'est lourd ?

Sujets :
- Couches empilées
- Infrastructure (baremetal vs VMs vs cloud)
- Linux et son rôle
- Container Runtime
- Est-ce que c'est lourd ? (NON!)
- Conteneurs vs VMs
- Stack complète visualisée

### 9. **CLARIFICATION-POD-PARTAGE.md**
**Durée** : 15-20 min | **Difficulté** : Facile-Moyen

Clarification :
- Qu'est-ce qu'un Pod réutilise vraiment ?
- Qu'est-ce qui est partagé vs isolé ?

Sujets :
- Ce qui est PARTAGÉ (Linux kernel, Docker daemon)
- Ce qui est ISOLÉ (filesystem, processus, réseau)
- Densité de Pods par nœud
- Flux de création d'un Pod

---

## ❓ FAQ & RÉPONSES

### **reponses.md** (26 Questions)
**Durée** : 2-3 heures | **Difficulté** : Variable

Questions couvertes :
1. CNI ?
2. Un seul master node ?
3. systemd ?
4. Modèle ISO et couches ?
5. Scheduler vs kubelet ?
6. FIFO ? ACID ?
7. gRPC ?
8. Secrets vs ConfigMaps ?
9. Services vs Deployments ?
10. États des nœuds ?
11. RBAC roles vs bindings ?
12. Leases ?
13. Admission controllers ?
14. ReplicaSet ?
15. apiVersion ?
16. Namespaces ?
17. Où sont les RoleBindings ?
18. Qu'est-ce qu'un webhook ?
19. 1 replica = 3 pods ?
20. Controllers sur master ?
21. Pods créés puis assignés ?
22. ClusterIP et accessModes ?
23. NFS dans Kubernetes ?
24. apiVersion suite ?
25. StatefulSet et DaemonSet ?
26. Container runtime où ?

### **reponses-2.md** (3 Questions)
**Durée** : 1-1.5 heures | **Difficulté** : Moyen-Haut

Questions couvertes :
1. TCP/UDP en détail (handshakes, séquence, flow control)
2. HTTP/1, HTTP/2, HTTP/3 (versions et évolution)
3. gRPC et Protobuf en profondeur (encoding, chiffrement)

### **reponses-3.md** (3 Questions)
**Durée** : 1-1.5 heures | **Difficulté** : Moyen

Questions couvertes :
1. OpenShift et Hypershift (distributions enterprise)
2. Kamaji (Kubernetes management léger)
3. Kubernetes comme nouvel OS (analogies, abstractions)

---

## 📋 INDEX PAR SUJET

Trouvez rapidement la réponse à votre question.

### **ARCHITECTURE & INFRASTRUCTURE**
| Sujet | Fichier | Section |
|-------|---------|---------|
| Architecture générale | 01 | Section 1 |
| Master vs Worker nodes | 01 | Section 2-4 |
| Composition des nœuds | 01 | Section 3-4 |
| Control Plane vs Data-Plane | 01 | Section 1 |
| HA du Control Plane | 01 | Section 5 |
| VMs vs Baremetal vs Cloud | 07 | Section 2 |
| Couches d'infrastructure | 07 | Section 1-2 |
| Linux et cgroups | 07 | Section 2 |
| Docker et container runtime | 07 | Section 3 |
| Conteneurs vs VMs | 07 | Section 4 |
| Est-ce que c'est lourd ? | 07 | Section 3 + Conclusion |
| Pod et partage ressources | CLARIFICATION | Complète |

### **STOCKAGE & PERSISTANCE**
| Sujet | Fichier | Section |
|-------|---------|---------|
| etcd (base de données) | 02 | Section 1-2 |
| Raft et consensus | 02 | Section 3-7 |
| Élection de leader | 02 | Section 5 |
| Snapshots | 02 | Section 6 |
| Cas pratique pannes | 02 | Section 6 |
| ACID dans Kubernetes | reponses | Q6 |
| Où l'état est stocké | 05 | Section 1-2 |
| Décalage etcd/réalité | 05 | Section 7 |

### **SÉCURITÉ & CONTRÔLE D'ACCÈS**
| Sujet | Fichier | Section |
|-------|---------|---------|
| Authentification vs Autorisation | 03 | Section 1 |
| RBAC fondamentaux | 03 | Section 2-5 |
| Roles et RoleBindings | reponses | Q11 |
| ServiceAccounts | 03 | Section 5 |
| Admission Controllers | 03 | Section 6-8 |
| Webhooks personnalisés | 03 | Section 8 |
| Webhooks en détail | reponses | Q18 |
| Où sont les RoleBindings ? | reponses | Q17 |

### **RÉSEAU & COMMUNICATION**
| Sujet | Fichier | Section |
|-------|---------|---------|
| TCP vs UDP | reponses-2 | Q1 |
| HTTP/1 vs HTTP/2 vs HTTP/3 | reponses-2 | Q2 |
| gRPC et Protocol Buffers | reponses-2 | Q3 |
| gRPC en Kubernetes | reponses | Q7 |
| CNI (Container Network Interface) | reponses | Q1 |
| Services et découverte | 04 | Section 6 |
| DNS dans Kubernetes | reponses | Voir index |

### **OBJETS KUBERNETES**
| Sujet | Fichier | Section |
|-------|---------|---------|
| Structure universelle | 04 | Section 1 |
| apiVersion | reponses | Q15 |
| Namespaces | reponses | Q16 |
| Pods | 04 | Section 1 |
| Deployments | 04 | Section 2-3 |
| ReplicaSets | 04 | Section 2-3 |
| ReplicaSet en détail | reponses | Q14 |
| StatefulSets | reponses | Q25 |
| DaemonSets | reponses | Q25 |
| Services | 04 | Section 6 |
| Services détail | reponses | Q9 |
| ConfigMaps | 04 | Section 6 |
| Secrets | 04 | Section 6 |
| Secrets vs ConfigMaps | reponses | Q8 |
| PersistentVolumes | 04 | Section 6 |
| Jobs et CronJobs | 04 | Section 6 |

### **ORCHESTRATION & CONTROLLERS**
| Sujet | Fichier | Section |
|-------|---------|---------|
| Boucle de réconciliation | 04 | Section 5 |
| Controllers | 04 | Section 4-6 |
| Combien de controllers ? | 04 | Section 3 |
| Scheduler | 05 | Section 4-5 |
| Scheduler détail | reponses | Q5 |
| Deployment Controller | 04 | Section 4 |
| ReplicaSet Controller | 04 | Section 4 |
| Cascade complète | 05 | Section 6 |
| Pods créés puis assignés | reponses | Q21 |

### **ÉCOSYSTÈME**
| Sujet | Fichier | Section |
|-------|---------|---------|
| Distributions K8s | 06 | Section 2 |
| Vanilla K8s | 06 | Section 2.1 |
| EKS/GKE/AKS | 06 | Section 2.2 |
| K3s | 06 | Section 2.3 |
| K0s | 06 | Section 2.3 |
| Minikube et kind | 06 | Section 2.3 |
| OpenShift | reponses-3 | Q1 |
| Hypershift | reponses-3 | Q1 |
| Kamaji | reponses-3 | Q2 |
| Éléments manquants | 06 | Section 3 |
| Storage solutions | 06 | Section 3.1 |
| Ingress Controllers | 06 | Section 3.2 |
| Service Mesh | 06 | Section 3.3 |
| Monitoring stacks | 06 | Section 3.4 |
| Logging solutions | 06 | Section 3.5 |
| Package managers | 06 | Section 3.6 |
| GitOps tools | 06 | Section 3.7 |
| Container registries | 06 | Section 3.8 |
| Secrets management | 06 | Section 3.9 |

### **CONCEPTS AVANCÉS**
| Sujet | Fichier | Section |
|-------|---------|---------|
| Leases | reponses | Q12 |
| Kubernetes comme OS | reponses-3 | Q3 |
| FIFO et ACID | reponses | Q6 |
| systemd | reponses | Q3 |
| Modèle ISO | reponses | Q4 |

---

## 🎯 GUIDE PAR MILESTONE

Navigation par étape de votre projet.

### **AVANT DE COMMENCER**
Lisez dans cet ordre :
1. README.md
2. 01-ARCHITECTURE-GLOBALE.md
3. 02-ETCD-ET-RAFT.md
4. 07-INFRASTRUCTURE-SOUS-K8S.md
5. 06-ECOSYSTEME-K8S.md

### **MILESTONE 1-2 : Infrastructure + Ingress + TLS**

**Concepts à maîtriser** :
- ✅ [01-ARCHITECTURE-GLOBALE.md](#1-01-architecture-globalmd) - Structure du cluster
- ✅ [reponses.md Q22](#-reponsesmd-26-questions) - ClusterIP et accessModes
- ✅ [reponses.md Q9](#-reponsesmd-26-questions) - Services vs Deployments
- ✅ [PLAN-ETUDES-PROFOND.md](#-plan-détudes-global) - Section "Milestone 1-2"

**À approfondir après** :
- Health Checks (readiness/liveness) → *Fichier à créer*
- Traefik en profondeur → *Fichier à créer*
- cert-manager → *Fichier à créer*

### **MILESTONE 3 : Security + OIDC**

**Concepts à maîtriser** :
- ✅ [03-RBAC-ET-ADMISSION.md](#3-03-rbac-et-admissionmd) - Sécurité complète
- ✅ [reponses.md Q11](#-reponsesmd-26-questions) - RBAC détail
- ✅ [reponses-3.md](#-reponses-3md-3-questions) - Concepts avancés
- ✅ [PLAN-ETUDES-PROFOND.md](#-plan-détudes-global) - Section "Milestone 3"

**À approfondir après** :
- Keycloak et OIDC → *Fichier à créer*
- Network Policies → *Fichier à créer*
- External Secrets → *Fichier à créer*

### **MILESTONE 4 : Monitoring + Logging**

**Concepts à maîtriser** :
- ✅ [06-ECOSYSTEME-K8S.md](#7-06-ecosysteme-k8smd) - Section 3.4 & 3.5

**À approfondir après** :
- Prometheus et PromQL → *Fichier à créer*
- Loki et LogQL → *Fichier à créer*
- Grafana → *Fichier à créer*

### **MILESTONE 5 : GitOps**

**Concepts à maîtriser** :
- ✅ [06-ECOSYSTEME-K8S.md](#7-06-ecosysteme-k8smd) - Section 3.6 & 3.7

**À approfondir après** :
- Kustomize en profondeur → *Fichier à créer*
- ArgoCD en profondeur → *Fichier à créer*

### **MILESTONE 6 : Application Deployment**

**Concepts à maîtriser** :
- ✅ [04-OBJETS-K8S-ET-CONTROLLERS.md](#5-04-objets-k8s-et-controllersmd) - Objets K8s
- ✅ [reponses.md Q25](#-reponsesmd-26-questions) - StatefulSet et DaemonSet
- ✅ [PLAN-ETUDES-PROFOND.md](#-plan-détudes-global) - Section "Milestone 6"

**À approfondir après** :
- StatefulSets en détail → *Fichier à créer*
- PersistentVolumes → *Fichier à créer*
- Helm en profondeur → *Fichier à créer*
- Health Checks → *Fichier à créer*
- Jobs et CronJob → *Fichier à créer*

---

## 📚 PLAN D'ÉTUDES GLOBAL

### **PLAN-ETUDES-PROFOND.md**
**Durée** : 20-30 min | **Difficulté** : Moyen

Analyse complète de :
- Ce qu'on a couvert
- Ce qui manque
- Classement par importance
- Plan par milestone
- Approche pour creuser en profondeur
- Fichiers à créer prioritairement

**À lire si** : Vous voulez savoir exactement quoi apprendre après les fondamentaux

---

## 🔍 COMMENT CHERCHER RAPIDEMENT

### **Par Concept**
1. Allez à [INDEX PAR SUJET](#-index-par-sujet)
2. Trouvez votre sujet
3. Cliquez sur le fichier
4. Naviguez vers la section

### **Par Question**
1. Cherchez dans [FAQ & RÉPONSES](#-faq--réponses)
2. Si pas trouvé, consultez [PLAN-ETUDES-PROFOND.md](#-plan-détudes-global)

### **Par Milestone**
1. Allez à [GUIDE PAR MILESTONE](#-guide-par-milestone)
2. Trouvez votre milestone
3. Suivez les recommandations

### **Pour Apprendre en Ordre**
1. Commencez par [COURS FONDAMENTAUX](#-cours-fondamentaux)
2. Suivez l'ordre de lecture
3. Complétez avec [FAQ & RÉPONSES](#-faq--réponses)
4. Consultez [PLAN-ETUDES-PROFOND.md](#-plan-détudes-global) pour approfondir

---

## 📊 STRUCTURE DES FICHIERS

```
kubernetes-theory/
├── INDEX.md ← VOUS ÊTES ICI
├── README.md (point d'entrée général)
│
├── COURS FONDAMENTAUX (01-07)
│   ├── 01-ARCHITECTURE-GLOBALE.md
│   ├── 02-ETCD-ET-RAFT.md
│   ├── 03-RBAC-ET-ADMISSION.md
│   ├── 04-OBJETS-K8S-ET-CONTROLLERS.md
│   ├── 05-ETAT-SYSTEME-ET-SCHEDULER.md
│   ├── 06-ECOSYSTEME-K8S.md
│   └── 07-INFRASTRUCTURE-SOUS-K8S.md
│
├── CLARIFICATIONS
│   └── CLARIFICATION-POD-PARTAGE.md
│
├── RÉPONSES AUX QUESTIONS
│   ├── reponses.md (26 questions)
│   ├── reponses-2.md (TCP/UDP, HTTP, gRPC)
│   └── reponses-3.md (OpenShift, Kamaji, K8s as OS)
│
├── PLANIFICATION
│   └── PLAN-ETUDES-PROFOND.md
│
└── questions (votre fichier de questions à remplir)
```

---

## 💡 CONSEILS DE NAVIGATION

1. **Utilisez Ctrl+F** pour chercher un mot-clé
2. **Chaque section a un titre clair** pour une navigation facile
3. **Les tableaux** récapitulent les informations rapidement
4. **Les analogies** rendent les concepts complexes accessibles
5. **Consultez README.md** pour une vue d'ensemble

---

## 📝 METTRE À JOUR L'INDEX

Quand des nouveaux fichiers sont créés, ils seront ajoutés :
- À [FAQ & RÉPONSES](#-faq--réponses) s'il y a des réponses
- À [COURS FONDAMENTAUX](#-cours-fondamentaux) s'il y a une théorie
- À [INDEX PAR SUJET](#-index-par-sujet) pour une recherche facile
- À [GUIDE PAR MILESTONE](#-guide-par-milestone) si pertinent

---

## 🎓 Vous Cherchez Quoi ?

- **"Je veux comprendre X"** → [INDEX PAR SUJET](#-index-par-sujet)
- **"Quelle est ma prochaine étape ?"** → [GUIDE PAR MILESTONE](#-guide-par-milestone)
- **"J'ai une question sur..."** → [FAQ & RÉPONSES](#-faq--réponses)
- **"Je veux un plan complet"** → [PLAN-ETUDES-PROFOND.md](#-plan-détudes-global)
- **"Par où je commence ?"** → [COURS FONDAMENTAUX](#-cours-fondamentaux)

---

**Bon apprentissage!** 🚀📚
