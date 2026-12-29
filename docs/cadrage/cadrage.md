# Cadrage du projet Kube

## 1. Objet du document

Ce document formalise le cadrage du projet Kube : objectifs, périmètre, organisation, jalons, responsabilités, livrables, règles de validation et principaux risques.

Il constitue une référence commune pour l'équipe. Il doit être complété avec les noms des membres, les dates cibles et les choix techniques retenus, puis mis à jour lorsqu'une décision importante modifie le périmètre ou l'architecture.

## 2. Objectif du projet

Le projet consiste à concevoir et déployer une plateforme Kubernetes complète sur trois instances AWS, puis à y convertir et déployer une application initialement fournie sous Docker Compose.

La solution doit notamment démontrer :

- un cluster Kubernetes reproductible, installé avec Ansible ;
- une séparation claire entre l'infrastructure et l'application ;
- une gestion déclarative par GitOps ;
- l'exposition de tous les services publics en HTTPS ;
- une authentification OIDC commune couvrant les outils et l'API Kubernetes ;
- la supervision des métriques et la centralisation des logs ;
- la gestion sécurisée des secrets ;
- la persistance de la base de données sur le système EFS fourni ;
- la haute disponibilité de l'application ;
- le contrôle des ressources par une politique d'admission native ;
- un déploiement progressif dans lequel une version défaillante ne reçoit pas de trafic.

## 3. Contraintes imposées

Les éléments suivants sont imposés par le sujet :

- trois nœuds AWS : `kube-1`, `kube-2` et `kube-3` ;
- `kube-1` comme control plane et worker ;
- `kube-2` et `kube-3` comme workers ;
- accès initial aux machines par AWS SSM Session Manager ;
- provisionnement et déploiement reproductibles avec Ansible ;
- exposition par un contrôleur Ingress ou une Gateway API accessible par NodePort ;
- résolution publique avec `sslip.io` ou `nip.io`, à partir de l'adresse publique stable de `kube-1` ;
- HTTPS avec cert-manager et Let's Encrypt ;
- authentification OIDC via Dex, fédérée avec un fournisseur d'identité déployé dans le cluster ;
- couverture OIDC de l'API Kubernetes, de `kubectl` et des outils déployés ;
- politique d'admission Kubernetes native avec `ValidatingAdmissionPolicy` et CEL ;
- registre privé authentifié pour l'image de l'application ;
- stockage persistant de la base de données sur le système EFS du groupe ;
- organisation GitOps avec Kustomize ;
- Helm Chart propre à l'application et chart officiel pour sa base de données ;
- séparation du périmètre infrastructure et du périmètre application, dans deux dépôts ou deux répertoires distincts ;
- documentation des procédures, commandes et choix techniques.

Les machines étant arrêtées chaque soir, la solution doit supporter leur redémarrage sans dépendre des adresses publiques variables des workers.

## 4. Périmètre fonctionnel

### 4.1 Infrastructure

- accès et préparation des instances AWS ;
- installation et configuration de Kubernetes ;
- réseau interne du cluster ;
- exposition publique des services ;
- stockage EFS ;
- automatisation Ansible ;
- procédures de reconstruction et de diagnostic.

### 4.2 Administration et observabilité

- interface d'administration Kubernetes ;
- collecte et visualisation des métriques ;
- règles d'alerte ;
- collecte et consultation des logs ;
- suivi de l'état du cluster et des applications.

### 4.3 GitOps

- opérateur GitOps ;
- dépôt ou répertoire GitOps de l'infrastructure ;
- dépôt ou répertoire GitOps de l'application ;
- organisation des manifestes avec Kustomize ;
- réconciliation, détection de dérive, synchronisation et suivi de santé.

### 4.4 Sécurité et identité

- fournisseur d'identité déployé dans le cluster ;
- fédération OIDC avec Dex ;
- authentification de l'API Kubernetes, de `kubectl` et des outils ;
- certificats TLS ;
- gestion sécurisée des secrets ;
- politique d'admission native ;
- droits d'accès Kubernetes.

### 4.5 Application

- analyse de l'application Docker Compose fournie sur MyEpitech ;
- construction et publication de l'image ;
- création du Helm Chart ;
- intégration du chart officiel de la base de données ;
- configuration, secrets, stockage et probes ;
- réplication et anti-affinité ;
- déploiement GitOps ;
- démonstration du comportement lors d'un rollout défaillant.

## 5. Décisions techniques à formaliser

Chaque décision doit être documentée avec son contexte, les options évaluées, le choix retenu et ses conséquences.

| Sujet | Options suggérées | Décision |
| --- | --- | --- |
| Exposition | Ingress ou Gateway API | À décider |
| Contrôleur réseau | Nginx, Traefik ou Envoy Gateway | À décider |
| Dashboard | Kubernetes Dashboard ou Headlamp | À décider |
| Monitoring | kube-prometheus ou VictoriaMetrics | À décider |
| GitOps | Argo CD ou Flux CD | À décider |
| Secrets GitOps | Sealed Secrets ou External Secrets | À décider |
| Fournisseur d'identité | Keycloak ou autre IdP compatible | À décider |
| Registre privé | Registre existant ou registre déployé par l'équipe | À décider |
| CronJob | Sauvegarde, maintenance ou rapport | À décider |

L'identité, le DNS, l'exposition et les certificats doivent être étudiés tôt, car ils conditionnent l'intégration de la majorité des composants.

## 6. Organisation des responsabilités

Les périmètres décrivent une propriété durable. Le RACI est défini séparément par livrable afin de représenter correctement les travaux qui traversent plusieurs périmètres.

| Code | Périmètre | Responsabilités principales | Propriétaire |
| --- | --- | --- | --- |
| PIL | Pilotage et architecture | Planning, capacité, risques, décisions, cohérence globale, documentation et soutenance | À attribuer |
| INF | Infrastructure Kubernetes | AWS, SSM, Ansible, Kubernetes, réseau, NodePort, EFS et reproductibilité | À attribuer |
| SEC | Sécurité et identité | OIDC, fournisseur d'identité, Dex, HTTPS, secrets, admission et RBAC | À attribuer |
| OPS | GitOps et observabilité | Argo CD ou Flux, Kustomize, monitoring, alertes, logs et dashboard | À attribuer |
| APP | Application et livraison | Docker, registre, Helm, base de données, probes, réplication et rollout | À attribuer |

Le propriétaire d'un périmètre garantit sa cohérence et son intégration, sans être nécessairement la seule personne qui réalise les tâches associées.

## 7. Règles RACI

- **R — Réalise** : produit le livrable ou exécute l'activité.
- **A — Valide** : garantit l'aboutissement et accepte le résultat.
- **C — Consulté** : contribue à la conception ou à la revue.
- **I — Informé** : suit l'avancement et les décisions.

Règles d'utilisation :

- chaque livrable doit avoir un seul `A` ;
- un livrable peut avoir plusieurs `R` lorsque leur contribution est explicite ;
- les jalons regroupent des livrables et ne remplacent pas leur RACI ;
- chaque ticket de réalisation doit avoir un responsable et un relecteur ;
- les responsabilités nominatives doivent remplacer les codes de périmètre après validation par l'équipe.

## 8. RACI initial par livrable

| Livrable ou activité | PIL | INF | SEC | OPS | APP |
| --- | :---: | :---: | :---: | :---: | :---: |
| Architecture cible et décisions structurantes | **A/R** | C | C | C | C |
| Inventaire et playbooks Ansible | C | **A/R** | C | C | I |
| Cluster Kubernetes reproductible | C | **A/R** | C | C | I |
| Réseau interne du cluster | I | **A/R** | C | C | I |
| Ingress ou Gateway et exposition NodePort | C | **A/R** | C | R | I |
| DNS public, cert-manager et HTTPS | I | R | **A/R** | C | I |
| Dépôt GitOps de l'infrastructure | C | C | I | **A/R** | I |
| Monitoring, alertes et tableaux de bord | I | C | C | **A/R** | C |
| Centralisation et consultation des logs | I | I | C | **A/R** | C |
| Dashboard d'administration | I | C | C | **A/R** | I |
| Fournisseur d'identité et Dex | C | C | **A/R** | R | I |
| OIDC sur l'API Kubernetes et `kubectl` | I | R | **A/R** | C | I |
| OIDC sur les outils déployés | I | I | **A** | **R** | C |
| Gestion sécurisée des Secrets | I | C | **A/R** | R | C |
| Politique d'admission CEL | I | C | **A/R** | C | C |
| Registre privé et authentification | I | C | C | C | **A/R** |
| Image applicative | I | I | C | C | **A/R** |
| Helm Chart de l'application | C | I | C | C | **A/R** |
| Déploiement et configuration de la base | I | C | C | C | **A/R** |
| Stockage EFS de la base | I | **A/R** | I | C | R |
| Requests, limits, labels et ConfigMaps | I | C | C | C | **A/R** |
| Replicas, anti-affinité et probes | I | C | C | C | **A/R** |
| CronJob opérationnel | I | C | C | C | **A/R** |
| Dépôt GitOps de l'application | C | I | C | **R** | **A/R** |
| Rollout défaillant sans interruption | C | I | C | **R** | **A/R** |
| Documentation et dossier de preuves | **A** | R | R | R | R |
| Préparation et répétition de la soutenance | **A/R** | R | R | R | R |

Ce RACI est une base de discussion. Il doit être rendu nominatif après prise en compte de la disponibilité et des compétences de chaque membre.

## 9. Roadmap et jalons

Un jalon représente un résultat vérifiable. Il est atteint uniquement lorsque ses livrables sont intégrés, documentés et démontrables.

| Jalon | Rôle | Attendu du projet correspondant | Résultat attendu | Livrables principaux | Responsable de passage | Date cible |
| --- | --- | --- | --- | --- | --- | --- |
| J0 — Cadrage validé | Fixer le périmètre, l'architecture, les responsabilités et les choix structurants. | Architecture cible, séparation infrastructure/application, organisation Git et documentation du projet. | L'équipe partage le périmètre, l'architecture cible et l'organisation. | Cadrage, choix initiaux, RACI nominatif, accès vérifiés. | PIL | À définir |
| J1 — Cluster reproductible | Préparer les nœuds avec Ansible, installer Kubernetes, configurer le réseau et joindre les workers. | Trois nœuds AWS, `kube-1` control plane et worker, `kube-2` et `kube-3` workers, reconstruction reproductible. | Les trois nœuds forment un cluster reconstruisible. | Inventaire, playbooks, cluster, réseau, procédure. | INF | À définir |
| J2 — Exposition HTTPS | Installer l'Ingress ou la Gateway, exposer par NodePort, configurer le DNS et les certificats. | Exposition par NodePort, résolution `sslip.io` ou `nip.io`, HTTPS avec cert-manager et Let's Encrypt. | Un service de test est accessible publiquement avec un certificat valide. | NodePort, DNS, Ingress ou Gateway, cert-manager. | SEC | À définir |
| J3 — GitOps infrastructure | Déclarer l'infrastructure dans Git et automatiser sa réconciliation. | GitOps, Kustomize et séparation du dépôt ou répertoire d'infrastructure et d'application. | Une modification Git est réconciliée automatiquement. | Opérateur GitOps, dépôt infrastructure, Kustomize. | OPS | À définir |
| J4 — Sécurité et identité | Mettre en place l'identité, les droits, les secrets et les contrôles d'admission. | OIDC pour l'API Kubernetes, `kubectl` et les outils, Dex ou IdP, secrets sécurisés, RBAC et `ValidatingAdmissionPolicy` avec CEL. | OIDC et les contrôles de sécurité sont démontrables. | IdP, Dex, OIDC, secrets, admission et RBAC. | SEC | À définir |
| J5 — Observabilité | Instrumenter le cluster et l'application pour suivre leur santé et diagnostiquer les incidents. | Métriques, alertes, logs centralisés et dashboard d'administration. | Un incident est observable dans les métriques et les logs. | Monitoring, alertes, Grafana, Loki, dashboard. | OPS | À définir |
| J6 — Application convertie | Transformer Docker Compose en image, Helm Chart et ressources Kubernetes. | Registre privé, Helm Chart, chart officiel de la base, configuration, probes, ressources et haute disponibilité. | L'application fonctionne dans Kubernetes avec Helm. | Image privée, chart, base, configuration, probes et replicas. | APP | À définir |
| J7 — Persistance et exploitation | Intégrer EFS et automatiser les opérations récurrentes. | Données de la base persistantes sur EFS, volume persistant et CronJob opérationnel. | Les données survivent au redémarrage et le CronJob fonctionne. | EFS, volume persistant, test de conservation, CronJob. | INF | À définir |
| J8 — GitOps application et rollout | Déployer l'application par Git et démontrer les stratégies de livraison. | GitOps application, Kustomize, déploiement progressif, rollback et version défaillante sans trafic. | Git déploie l'application et une version défaillante ne reçoit pas de trafic. | Dépôt application, synchronisation et santé, rolling update, scénario de panne. | APP | À définir |
| J9 — Livraison et soutenance | Rassembler les preuves, répéter les scénarios et rendre la solution présentable. | Documentation technique, procédures, matrice exigences/preuves et démonstration complète. | La solution complète est reproductible, documentée et présentable. | Recette, preuves, documentation, slides et répétition. | PIL | À définir |

## 10. Critères de passage des jalons

### J0 — Cadrage validé

- chaque exigence est associée à un livrable ;
- les propriétaires des périmètres sont nommés ;
- le RACI nominatif est accepté ;
- les accès AWS, Git et registre sont vérifiés ;
- les principales décisions techniques ont un responsable et une échéance.

### J1 — Cluster reproductible

- les trois nœuds sont `Ready` ;
- l'installation est réalisée par Ansible ;
- un autre membre peut rejouer la procédure ;
- aucun lien interne ne dépend de l'adresse publique variable d'un worker.

### J2 — Exposition HTTPS

- un service est accessible via le nom public retenu ;
- le certificat TLS est valide ;
- le trafic HTTP est redirigé ou refusé selon la politique choisie ;
- la procédure reste fonctionnelle après redémarrage des VM.

### J3 — GitOps infrastructure

- l'état désiré est stocké dans Git ;
- une modification Git est appliquée automatiquement ;
- l'état de synchronisation et de santé est visible ;
- une dérive manuelle peut être détectée ou corrigée.

### J4 — Sécurité et identité

- un utilisateur autorisé accède à Kubernetes et aux outils avec OIDC ;
- un utilisateur non autorisé est refusé ;
- aucun secret en clair n'est committé ;
- une ressource non conforme est rejetée par la politique d'admission.

### J5 — Observabilité

- les métriques du cluster et de l'application sont visibles ;
- une alerte test peut être déclenchée ;
- les logs d'un pod peuvent être retrouvés ;
- les interfaces exposées utilisent HTTPS et OIDC.

### J6 — Application convertie

- l'image provient du registre privé ;
- le déploiement est réalisé par Helm ;
- la base utilise son chart officiel ;
- les ressources ont des labels, requests et limits ;
- les secrets et la configuration sont séparés ;
- les replicas applicatifs sont répartis sur plusieurs nœuds.

### J7 — Persistance et exploitation

- les données survivent à la suppression et à la recréation du pod de base de données ;
- le volume utilise l'EFS fourni ;
- le CronJob s'exécute correctement ;
- son résultat ou son effet peut être vérifié.

### J8 — GitOps application et rollout

- un changement de version est réalisé par commit Git ;
- les statuts de synchronisation et de santé sont visibles ;
- l'application reste disponible pendant un déploiement normal ;
- une version dont la readiness probe échoue ne reçoit pas de trafic ;
- l'ancienne version continue de servir les requêtes.

### J9 — Livraison et soutenance

- les exigences obligatoires possèdent une preuve ;
- la documentation permet de reconstruire et d'exploiter la solution ;
- la démonstration a été répétée et chronométrée ;
- chaque membre maîtrise son domaine et comprend l'architecture globale ;
- un scénario de secours est préparé pour les dépendances externes fragiles.

## 11. Organisation des dépôts

Deux organisations sont autorisées : deux dépôts indépendants ou deux répertoires clairement séparés dans un même dépôt.

Structure indicative :

```text
.
├── ansible/
│   ├── inventories/
│   ├── playbooks/
│   └── roles/
├── infrastructure/
│   ├── base/
│   ├── components/
│   └── overlays/
├── application/
│   ├── chart/
│   ├── base/
│   └── overlays/
├── docs/
│   ├── architecture/
│   ├── cadrage/
│   ├── decisions/
│   ├── procedures/
│   └── preuves/
└── README.md
```

La structure définitive pourra évoluer, mais la séparation entre infrastructure, application, automatisation et documentation doit rester explicite.

## 12. Règles de travail et définition de terminé

Un livrable est considéré comme terminé lorsqu'il est :

- intégré dans la branche de référence ;
- relu par au moins un autre membre ;
- reproductible à partir de la documentation ;
- déployé par le mécanisme prévu, sans étape manuelle cachée ;
- testé selon ses critères d'acceptation ;
- accompagné d'une preuve exploitable pour la soutenance ;
- intégré aux autres composants concernés ;
- exempt de secret en clair.

Règles complémentaires :

- Git constitue la référence pour le code, les manifestes et la documentation ;
- l'outil de gestion de projet constitue la référence pour les tâches, responsables, dates et dépendances ;
- les changements d'infrastructure et d'application passent par GitOps dès que le socle le permet ;
- toute décision structurante est conservée dans un document de décision ;
- les preuves sont collectées en continu et non à la fin du projet ;
- les bonus ne sont engagés qu'après validation du socle obligatoire.

## 13. Documentation attendue

- vue d'ensemble et diagramme d'architecture ;
- rôle et dépendances de chaque composant ;
- accès aux instances et prérequis ;
- installation complète avec Ansible ;
- reconstruction du cluster ;
- configuration du stockage EFS ;
- configuration du DNS et des certificats ;
- configuration OIDC de Kubernetes, de `kubectl` et des outils ;
- fonctionnement des deux périmètres GitOps ;
- construction et publication de l'image ;
- installation et configuration de l'application ;
- commandes de diagnostic ;
- procédure de sauvegarde ou de maintenance du CronJob ;
- scénario de rollout normal et défaillant ;
- limites connues et procédures de secours.

## 14. Scénario de démonstration cible

La démonstration doit permettre de montrer, dans un ordre maîtrisé :

1. le rôle des trois machines et l'architecture générale ;
2. la création ou la reconstruction du cluster avec Ansible ;
3. la santé des nœuds et des composants ;
4. l'accès HTTPS et l'authentification OIDC ;
5. l'état de synchronisation GitOps de l'infrastructure et de l'application ;
6. les métriques, alertes et logs ;
7. le stockage persistant de la base ;
8. le refus d'une ressource par la politique d'admission ;
9. le déploiement d'une nouvelle version par commit Git ;
10. le déploiement d'une version volontairement défaillante ;
11. le maintien du trafic sur la version fonctionnelle ;
12. la correction ou le rollback de la version défaillante.

## 15. Risques principaux

| Risque | Impact | Réponse prévue | Propriétaire |
| --- | --- | --- | --- |
| Cluster non reproductible | Démonstration Ansible impossible | Reconstruction anticipée par un autre membre et journalisation des prérequis | INF |
| OIDC traité trop tard | Reconfiguration de tous les outils | Concevoir tôt les domaines, clients, groupes et flux d'authentification | SEC |
| Dépendance aux IP publiques des workers | Rupture après chaque redémarrage | Utiliser les adresses privées pour le cluster et l'IP stable de `kube-1` pour l'entrée publique | INF |
| Certificats impossibles à émettre | Services publics non conformes | Valider DNS, ports et Let's Encrypt avec un service de test dès J2 | SEC |
| EFS mal intégré | Perte ou indisponibilité des données | Réaliser un POC de volume persistant avant l'intégration de la base | INF |
| Secrets committés en clair | Non-conformité et fuite de données | Installer tôt la solution de secrets et ajouter des contrôles dans le dépôt | SEC |
| GitOps contourné par des actions manuelles | Démonstration non reproductible | Documenter l'amorçage et imposer Git comme source de vérité après bootstrap | OPS |
| Application non adaptée à plusieurs replicas | Haute disponibilité non démontrable | Identifier tôt les états locaux, sessions, volumes et dépendances | APP |
| Readiness probe insuffisante | Version défectueuse mise en service | Tester une panne réaliste et vérifier effectivement le trafic | APP |
| Observabilité préparée trop tard | Absence de preuves pendant la soutenance | Définir les métriques, logs et alertes attendus avant le déploiement final | OPS |
| Documentation concentrée en fin de projet | Procédures incomplètes | Mettre à jour les procédures et preuves à chaque jalon | PIL |
| Démonstration dépendante d'une personne | Blocage en cas d'absence | Prévoir un binôme secondaire sur Ansible, OIDC et GitOps | PIL |

## 16. Bonus, après validation du socle obligatoire

- multi-tenancy et protection de Prometheus et Loki avec `kube-rbac-proxy` ;
- analyse de sécurité des artefacts Helm ;
- RBAC fin ;
- renforcement des politiques réseau ;
- réduction de la taille des images ;
- preuve de zéro interruption avec des requêtes HTTP continues ;
- procédure documentée de mise à niveau du cluster.

## 17. Points à compléter ou valider

- [ ] Ajouter les noms et disponibilités des membres de l'équipe.
- [ ] Attribuer les cinq périmètres de responsabilité.
- [ ] Rendre le RACI nominatif et le faire accepter par l'équipe.
- [ ] Ajouter les dates cibles des jalons.
- [ ] Confirmer les accès AWS SSM et les adresses privées des instances.
- [ ] Récupérer et analyser l'application fournie sur MyEpitech.
- [ ] Choisir les outils laissés libres par le sujet.
- [ ] Confirmer la stratégie de dépôt : deux dépôts ou deux répertoires.
- [ ] Confirmer la solution de registre privé.
- [ ] Définir les conventions de branches, revues et validation.
- [ ] Définir le besoin opérationnel couvert par le CronJob.
- [ ] Formaliser le scénario précis de démonstration.

## 18. Validation du cadrage

Le cadrage est validé lorsque :

- le périmètre et les contraintes sont compris par tous ;
- les responsabilités sont nominatives ;
- chaque livrable possède un `A` unique ;
- les jalons ont une date et un responsable de passage ;
- les choix structurants ont été pris ou disposent d'une échéance de décision ;
- les accès nécessaires ont été vérifiés ;
- chaque membre connaît ses premiers livrables et leurs critères d'acceptation.
