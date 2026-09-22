# 01 — Fondamentaux Kubernetes

## Pourquoi ce chapitre

Tout le reste du projet (Ansible, GitOps, sécurité) repose sur une compréhension solide de l'architecture Kubernetes et de ses objets de base. C'est aussi ce qu'on te demandera d'expliquer en premier en soutenance : "l'architecture de ton infrastructure" (cadrage §14, point 1).

## Architecture d'un cluster

Un cluster Kubernetes est composé de deux types de nœuds :

- **Control plane** : le cerveau du cluster. Composants :
  - `kube-apiserver` — point d'entrée unique de l'API, toute interaction passe par lui (kubectl, opérateurs, kubelet...) ;
  - `etcd` — base de données clé/valeur qui stocke l'état désiré et l'état observé du cluster ;
  - `kube-scheduler` — décide sur quel nœud placer un pod non planifié, selon les ressources dispo, les règles d'affinité, les taints/tolerations ;
  - `kube-controller-manager` — boucle de réconciliation permanente (deployments, replicasets, nodes...) qui compare l'état désiré (etcd) à l'état réel et corrige les écarts.
- **Worker node** : exécute les charges de travail. Composants :
  - `kubelet` — agent qui dialogue avec l'apiserver et pilote le runtime de conteneurs (containerd) ;
  - `kube-proxy` — gère les règles réseau (iptables/IPVS) pour le service networking ;
  - un **Container Network Interface (CNI)** (Flannel, Calico, Cilium...) qui fournit la mise en réseau pod-à-pod.

Dans le projet : `kube-1` cumule control plane + worker, `kube-2` et `kube-3` sont workers purs. Ce mélange control-plane/worker sur `kube-1` est une contrainte de lab (une seule machine à IP publique stable) — en production on isolerait le control plane.

## Le principe de réconciliation

Kubernetes ne "fait" rien directement : tu déclares un **état désiré** (via un manifeste YAML appliqué à l'API), et des contrôleurs comparent en boucle cet état désiré à l'état réel, puis corrigent les écarts. C'est le fondement de GitOps (chapitre 10) : Git devient la source de vérité de l'état désiré.

## Objets de base à maîtriser

| Objet | Rôle |
| --- | --- |
| `Pod` | Plus petite unité déployable ; un ou plusieurs conteneurs partageant réseau et volumes |
| `Deployment` | Gère un `ReplicaSet` de pods identiques, pilote les rolling updates |
| `StatefulSet` | Comme un Deployment mais avec identité stable (nom, volume) — utile pour les bases de données |
| `Service` | Point d'accès réseau stable (ClusterIP/NodePort/LoadBalancer) vers un ensemble de pods sélectionnés par labels |
| `ConfigMap` / `Secret` | Configuration et données sensibles injectées dans les pods (chapitre 05) |
| `PersistentVolume` / `PersistentVolumeClaim` | Stockage persistant (chapitre 06) |
| `Namespace` | Cloisonnement logique des ressources |
| `Ingress` / `Gateway` | Exposition HTTP(S) (chapitre 03) |
| `CronJob` / `Job` | Tâches planifiées ou ponctuelles (chapitre 12) |
| `ValidatingAdmissionPolicy` | Contrôle déclaratif des requêtes à l'apiserver (chapitre 14) |

## Labels, selectors, annotations

- Les **labels** sont des paires clé/valeur qui identifient les ressources (`app: myapp`, `tier: backend`). Les `Service`, `Deployment` et les règles réseau s'appuient dessus via des **selectors**.
- Le sujet impose de suivre les [recommandations Kubernetes de labels standards](https://kubernetes.io/docs/concepts/overview/working-with-objects/common-labels/) : `app.kubernetes.io/name`, `app.kubernetes.io/instance`, `app.kubernetes.io/version`, `app.kubernetes.io/component`, `app.kubernetes.io/part-of`, `app.kubernetes.io/managed-by`. Applique-les systématiquement — c'est un critère de best practice explicite du sujet.
- Les **annotations** portent des métadonnées non identifiantes (utilisées massivement par les contrôleurs Ingress, cert-manager, ArgoCD...).

## Requests et limits

```yaml
resources:
  requests:
    cpu: "100m"
    memory: "128Mi"
  limits:
    cpu: "500m"
    memory: "256Mi"
```

- **requests** : ce que le scheduler réserve garanti sur le nœud (sert au placement).
- **limits** : le plafond ; dépasser la limite mémoire tue le pod (OOMKilled), dépasser la limite CPU throttle le conteneur.
- Exigé par le sujet sur **toutes** les ressources — et c'est aussi un bon candidat de règle pour la ValidatingAdmissionPolicy (chapitre 14).

## Probes : liveness, readiness, startup

- **livenessProbe** : si elle échoue, kubelet redémarre le conteneur (il est "vivant mais bloqué").
- **readinessProbe** : si elle échoue, le pod est retiré des endpoints du `Service` — il ne reçoit plus de trafic, mais n'est pas redémarré.
- **startupProbe** : protège les apps à démarrage lent en désactivant liveness/readiness le temps du démarrage.

C'est la **readinessProbe** qui est au cœur du scénario de démonstration du sujet : une version défaillante avec une readiness probe qui échoue ne doit jamais recevoir de trafic, pendant que l'ancienne version continue de servir (voir chapitre 16).

```yaml
readinessProbe:
  httpGet:
    path: /healthz
    port: 8080
  initialDelaySeconds: 5
  periodSeconds: 10
  failureThreshold: 3
```

## Affinité et anti-affinité

Le sujet exige que les réplicas d'un même service tournent sur des nœuds différents. Cela se fait avec une **podAntiAffinity** :

```yaml
affinity:
  podAntiAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
      - labelSelector:
          matchExpressions:
            - key: app.kubernetes.io/name
              operator: In
              values: ["monapp"]
        topologyKey: kubernetes.io/hostname
```

`requiredDuringScheduling` = règle dure (le pod ne sera pas placé si elle n'est pas respectée) ; `preferredDuringScheduling` = règle souple (best effort). Avec 2 workers seulement, attention au nombre de réplicas vs. nombre de nœuds disponibles.

## Commandes kubectl indispensables

```bash
kubectl get nodes -o wide
kubectl get pods -A
kubectl describe pod <pod>          # évènements, erreurs de scheduling
kubectl logs <pod> -c <container> -f
kubectl exec -it <pod> -- sh
kubectl rollout status deployment/<name>
kubectl rollout undo deployment/<name>
kubectl top pods                     # nécessite metrics-server
```

## À retenir pour la soutenance

Sois capable de dessiner et commenter : control plane / workers, flux d'une requête `kubectl apply` jusqu'au pod qui tourne, et le rôle de chaque composant (apiserver, etcd, scheduler, controller-manager, kubelet, kube-proxy, CNI).
