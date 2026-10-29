# Questions d'Architecture Kubernetes - T-CLO-901

**Formation**: Epitech Rennes · FU2 du vendredi 20/11  
**Intervenant**: Victor Poiraud  
**Candidat**: Arthur Broudoux  
**Date de révision**: 

---

## Format de révision

✅ **Répondez avec des réponses courtes** (1-3 lignes max)  
📊 **Je vais noter vos réponses** (complet/correct/partiel/incomplet)  
📚 **Je complète les cours** sur les domaines faibles

---

## 1. Vue d'ensemble (5 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 1 | Base | Quel composant est le seul à lire et écrire dans etcd ? | |
| 2 | Solide | Les composants s'appellent-ils entre eux ? Le scheduler parle-t-il au kubelet ? | |
| 3 | Solide | Que veulent dire « état désiré » et « état réel » ? | |
| 4 | Base | Différence entre un Pod, un ReplicaSet et un Deployment ? | |
| 5 | Expert | Pourquoi Kubernetes est-il déclaratif plutôt qu'impératif ? | |

---

## 2. kube-apiserver (6 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 6 | Base | Que fait kube-apiserver ? | |
| 7 | Solide | Dans quel ordre une requête d'écriture traverse-t-elle l'API server ? | |
| 8 | Solide | Qu'est-ce qu'un watch, et pourquoi tout le cluster repose-t-il dessus ? | |
| 9 | Expert | Peut-on avoir plusieurs API servers ? Que faut-il mettre devant ? | |
| 10 | Base | Comment kubectl sait-il à quel cluster parler et qui vous êtes ? | |
| 11 | Expert | Que signifie `apiVersion: apps/v1` ? | |

---

## 3. etcd (6 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 12 | Base | Que stocke etcd ? | |
| 13 | Solide | Pourquoi parle-t-on de quorum pour etcd ? | |
| 14 | Solide | Pourquoi un nombre impair de membres etcd ? | |
| 15 | Solide | Comment sauvegarder etcd ? | |
| 16 | Expert | Que se passe-t-il si etcd perd le quorum ? | |
| 17 | Expert | Où tourne etcd dans kubeadm, et quelle autre topologie existe ? | |

12. l'etat en temps reel du cluster
13. je ne sais pas
14. je ne sais pas
15. en passant par api-server
16. il y a des divergences entre l'etat souhaite et l'etat reel du cluster
17. oula c'est dur la 

---

## 4. kube-scheduler (4 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 18 | Base | Que fait le scheduler ? | |
| 19 | Solide | Comment le scheduler choisit-il le nœud ? | |
| 20 | Solide | Pourquoi vos pods applicatifs ne vont-ils pas sur le control plane ? | |
| 21 | Expert | Que se passe-t-il si un pod précise déjà nodeName ? | |

---

## 5. Contrôleurs et réconciliation (6 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 22 | Base | Qu'est-ce qu'une boucle de réconciliation ? | |
| 23 | Base | Vous supprimez un pod géré par un Deployment. Qui le recrée, et comment ? | |
| 24 | Solide | Que contient kube-controller-manager ? | |
| 25 | Solide | Quand on supprime un Deployment, pourquoi ses pods disparaissent-ils aussi ? | |
| 26 | Solide | Que fait le contrôleur de nœuds ? | |
| 27 | Expert | Que fait un cloud-controller-manager ? | |

---

## 6. kubelet et runtime (7 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 28 | Base | Que fait le kubelet ? | |
| 29 | Solide | Qu'est-ce qu'un static pod ? | |
| 30 | Solide | Comment kubeadm fait-il tourner l'API server, s'il n'y a pas encore d'API pour le planifier ? | |
| 31 | Base | Qu'est-ce que la CRI, et quel runtime utilisez-vous ? | |
| 32 | Solide | Docker n'est plus le runtime : vos images Docker marchent-elles quand même ? | |
| 33 | Expert | Que fait containerd quand il crée un pod ? | |
| 34 | Expert | Comment le kubelet signale-t-il que son nœud est vivant ? | |

---

## 7. Réseau, Services, DNS (9 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 35 | Solide | Quelles sont les règles de base du réseau Kubernetes ? | |
| 36 | Solide | Qui applique les NetworkPolicy ? | |
| 37 | Base | Pourquoi passer par un Service plutôt que par l'IP d'un pod ? | |
| 38 | Base | Différence entre ClusterIP, NodePort et LoadBalancer ? | |
| 39 | Solide | Que fait kube-proxy ? | |
| 40 | Expert | Pourquoi un ping vers une ClusterIP ne répond-il souvent pas ? | |
| 41 | Base | Comment votre appli trouve-t-elle la base par son nom ? | |
| 42 | Solide | Qu'est-ce qu'une EndpointSlice ? | |
| 43 | Base | À quoi servent les labels et les sélecteurs ? | |

---

## 8. Flux de bout en bout (3 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 44 | Base | Que se passe-t-il quand vous tapez `kubectl get pods` ? | |
| 45 | Solide | Que se passe-t-il quand vous tapez `kubectl logs` ou `kubectl exec` ? | |
| 46 | Expert | Que se passe-t-il entre `kubectl scale --replicas=5` et les nouveaux pods ? | |

---

## 9. Scénarios de panne (6 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 47 | Solide | L'API server tombe. Vos pods continuent-ils de tourner ? | |
| 48 | Solide | Le scheduler tombe. Qu'observez-vous ? | |
| 49 | Solide | Le controller-manager tombe. Qu'est-ce qui ne marche plus ? | |
| 50 | Solide | Le kubelet d'un worker s'arrête. Que se passe-t-il ? | |
| 51 | Base | Juste après kubeadm init, le nœud est NotReady et CoreDNS reste Pending. Pourquoi ? | |
| 52 | Expert | kube-proxy s'arrête sur un nœud. Les Services marchent-ils encore ? | |

---

## 10. kubeadm et Ansible (11 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 53 | Base | Quelles grandes étapes enchaîne kubeadm init ? | |
| 54 | Solide | Que contient `/etc/kubernetes/pki` ? | |
| 55 | Base | Que contient admin.conf, et pourquoi le protéger ? | |
| 56 | Solide | À quoi servent le jeton et le hash dans `kubeadm join` ? | |
| 57 | Base | Pourquoi désactiver le swap sur les nœuds ? | |
| 58 | Solide | Pourquoi le cgroup driver doit-il être le même pour kubelet et containerd ? | |
| 59 | Solide | Pourquoi la plage d'IP des pods doit-elle correspondre au CNI ? | |
| 60 | Base | Quels ports doivent être ouverts entre les machines ? | |
| 61 | Solide | Que contient votre inventaire, et comment le playbook sait-il qui est control plane ? | |
| 62 | Expert | Faut-il des tâches shell partout dans le playbook ? | |
| 63 | Expert | Que se passe-t-il si l'adresse de l'API server change ? | |

---

## 11. Sécurité d'une requête (2 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 64 | Solide | Comment fonctionne RBAC ? | |
| 65 | Solide | Comment un pod s'authentifie-t-il auprès de l'API ? | |

---

## 12. Débogage (5 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 66 | Base | Un pod est en CrashLoopBackOff. Que faites-vous ? | |
| 67 | Base | ImagePullBackOff : quelles causes possibles ? | |
| 68 | Solide | Un nœud est NotReady. Votre démarche ? | |
| 69 | Solide | Le Service ne répond pas alors que les pods tournent. Première vérification ? | |
| 70 | Solide | kubectl renvoie « connection refused » sur le port 6443. Pistes ? | |

---

## 13. Bases réseau (9 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 71 | Base | Que signifie 10.0.0.0/16, et combien d'adresses ce bloc contient-il ? | |
| 72 | Base | Que désigne un préfixe /32 ? | |
| 73 | Base | Quelles plages d'adresses sont réservées aux réseaux privés, et pourquoi ? | |
| 74 | Base | Quelle différence entre la couche 2 et la couche 3 du modèle OSI ? | |
| 75 | Solide | À quoi sert la traduction d'adresses (NAT), et où en rencontrez-vous sur AWS ? | |
| 76 | Solide | Qu'est-ce qu'une DMZ ? | |
| 77 | Solide | Qu'est-ce qu'un réseau défini par logiciel (SDN) ? | |
| 78 | Solide | Quelle différence entre un security group AWS et une NetworkPolicy ? | |
| 79 | Expert | Quelle différence entre un mode overlay (VXLAN) et un mode routé ? | |

---

## 14. Objets et manifestes (8 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 80 | Base | Quels sont les 4 champs au premier niveau des manifestes Kubernetes ? | |
| 81 | Base | Comment retrouver les champs qu'accepte un objet Kubernetes ? | |
| 82 | Base | À quoi sert un DaemonSet ? Citez-en un qui tourne dans votre cluster. | |
| 83 | Solide | Quelle différence entre un label et une annotation ? | |
| 84 | Solide | À quoi sert un namespace, et qu'est-ce qu'il n'isole pas ? | |
| 85 | Solide | Quelle différence entre un Deployment et un StatefulSet ? | |
| 86 | Solide | Comment le contenu d'une ConfigMap arrive-t-il dans un conteneur ? | |
| 87 | Expert | Que fait `kubectl apply --dry-run=server` vs `--dry-run=client` ? | |

---

## 15. Linux, conteneurs et Ansible (7 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 88 | Base | Quels mécanismes du noyau Linux isolent un conteneur ? | |
| 89 | Base | Qu'est-ce qu'une image de conteneur, et pourquoi parle-t-on de couches ? | |
| 90 | Base | Dans Ansible : différence entre un module, une tâche, un play et un playbook ? | |
| 91 | Solide | Quelle différence entre le tag et le digest d'une image ? Pourquoi latest est problématique ? | |
| 92 | Solide | Quel réglage du noyau Kubernetes demande-t-il d'activer avant le runtime ? Pourquoi ? | |
| 93 | Solide | À quoi sert un handler dans Ansible, et quand s'exécute-t-il ? | |
| 94 | Solide | Qu'est-ce qu'un rôle Ansible, et pourquoi structurer un playbook en rôles ? | |

---

## 16. Exposition, HTTPS et observabilité (6 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 95 | Base | Quelle différence entre un Service et un Ingress ? | |
| 96 | Solide | Comment une règle Ingress/HTTPRoute choisit-elle le Service ? | |
| 97 | Solide | Où la connexion TLS se termine-t-elle pour une requête HTTPS ? Que reçoit le pod ? | |
| 98 | Solide | Collecter des métriques en mode pull ou push : quelle différence ? | |
| 99 | Solide | Quelle différence entre metrics-server et une chaîne de supervision complète ? | |
| 100 | Expert | Qu'est-ce que la cardinalité d'une métrique, et pourquoi un label userid est-il dangereux ? | |

---

## Questions Bonus (5 questions)

| Q | Niveau | Question | Réponse |
|---|--------|----------|---------|
| 101 | Base | Qu'est-ce qu'un mutating webhook et comment affecte-t-il une requête ? | |
| 102 | Base | Comment fonctionne requests et limits (CPU/mémoire) ? | |
| 103 | Solide | Comment fonctionne l'affinity et qu'est-ce qu'elle permet ? | |
| 104 | Solide | Que sont les taints et les tolérances, à quoi servent-elles ? | |
| 105 | Expert | Qu'est-ce qu'un operator Kubernetes, et comment diffère-t-il d'un Helm chart ? | |

---

## ⏭️ Prochaines étapes

Une fois vos réponses complétées, partagez-les et je vais :
1. **Évaluer** chaque réponse ✓/⚠️/✗
2. **Identifier** les domaines faibles
3. **Compléter les cours** sur ces domaines
4. **Relancer** la révision jusqu'à 100% maîtrise
