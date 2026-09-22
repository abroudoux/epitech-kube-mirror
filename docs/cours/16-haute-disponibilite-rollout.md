# 16 — Haute disponibilité et déploiement progressif ⚠ imposé

## Pourquoi ce chapitre

C'est le scénario central de la démonstration live : "a progressive deployment: the application stays available throughout the rollout, and a faulty new version does not take over — the previous version keeps serving", avec une version volontairement défaillante à préparer (readiness probe en échec) pour prouver que le trafic ne bascule jamais dessus.

## Trois ingrédients qui doivent fonctionner ensemble

1. **Plusieurs réplicas répartis sur des nœuds différents** (chapitre 01 — anti-affinité).
2. **Une readiness probe fiable**, qui reflète vraiment l'état de santé applicatif (pas juste "le process tourne").
3. **Une stratégie de rollout qui respecte la disponibilité** pendant la mise à jour.

Si un seul des trois manque, la démo échoue : sans anti-affinité, la perte d'un nœud tue tous les réplicas ; sans readiness probe fiable, une version cassée reçoit quand même du trafic ; sans bonne stratégie de rollout, l'ancienne version peut être supprimée avant que la nouvelle soit prête.

## Stratégie de rollout par défaut : `RollingUpdate`

```yaml
spec:
  replicas: 3
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxUnavailable: 0    # ne jamais descendre sous le nombre de réplicas désiré
      maxSurge: 1          # autorise 1 pod en plus pendant la transition
  template:
    spec:
      containers:
        - name: myapp
          readinessProbe:
            httpGet: { path: /healthz, port: 8080 }
            periodSeconds: 5
            failureThreshold: 2
```

Avec `maxUnavailable: 0`, Kubernetes ne retire jamais un ancien pod tant que le nouveau n'est pas `Ready` — c'est ce qui garantit qu'"the application stays available throughout the rollout". Le contrôleur de Deployment démarre les nouveaux pods, attend qu'ils passent Ready (readiness probe), **puis seulement** commence à retirer les anciens.

## Le scénario "version défaillante" à préparer volontairement

Le sujet demande explicitement d'enrichir la nouvelle version d'un défaut pour le démontrer :

```yaml
readinessProbe:
  httpGet:
    path: /healthz
    port: 8080
```

Fais en sorte que la v2 réponde un code d'erreur (500) ou timeout sur `/healthz` — via une variable d'environnement de test (`SIMULATE_FAILURE=true`) plutôt qu'un vrai bug caché, pour rester maîtrisé et reproductible. Résultat attendu :

- les nouveaux pods restent `Running` mais `0/1 Ready` ;
- le `Deployment` reste bloqué en rollout (`kubectl rollout status` ne se termine jamais) ;
- le `Service` continue de router **uniquement** vers les anciens pods (toujours Ready) — donc **zéro interruption de service perçue côté utilisateur**, malgré le déploiement raté.

```bash
kubectl set image deployment/myapp myapp=<registre>/myapp:2.0.0-faulty
kubectl rollout status deployment/myapp     # reste bloqué, montre le problème
curl https://app.<ip>.sslip.io/            # continue de répondre normalement (v1)
kubectl rollout undo deployment/myapp       # retour arrière propre
```

## GitOps + rollout : où se passe la décision

En régime GitOps (chapitre 10), le déclencheur du rollout n'est pas `kubectl set image` mais un **commit Git** modifiant le tag d'image dans le values Helm ou le manifeste Kustomize — l'opérateur (ArgoCD/FluxCD) applique le changement et Kubernetes exécute le `RollingUpdate` normalement. Le statut `Progressing`/`Degraded` (ArgoCD) ou l'état de santé du `Kustomization` (Flux) doit refléter ce blocage — c'est exactement le "health" que le sujet demande de vérifier.

## Bonus : aller plus loin avec un outil de canary/rollback (chapitre 17)

- **Argo Rollouts** remplace le `Deployment` standard par une CRD `Rollout` qui ajoute des stratégies `Canary` (basculer progressivement 10%, 25%, 50%... du trafic) ou `BlueGreen` (bascule complète après validation), avec des `AnalysisTemplate` pouvant interroger Prometheus pour auto-abort si les métriques se dégradent. Optionnel selon le sujet ("optionally a canary/rollback tool") mais un vrai plus pour la démo si le temps le permet.
- Sans cet outil, un `RollingUpdate` bien réglé avec `maxUnavailable: 0` et une readiness probe fiable suffit largement à satisfaire l'exigence obligatoire.

## Points de vigilance

- Avec seulement 2-3 workers et de l'anti-affinité stricte (`requiredDuringScheduling`), vérifie que le nombre de réplicas demandé peut effectivement être placé (pas plus de réplicas anti-affines que de nœuds disponibles), sinon des pods resteront `Pending`.
- `maxSurge` a besoin de capacité CPU/RAM disponible pour faire tourner temporairement un pod en plus — vérifie les requests/limits (chapitre 01) par rapport à la capacité réelle des nœuds.
- Le test de "zéro-downtime" (bonus) se prouve avec un client qui tape en boucle sur l'endpoint pendant le rollout (`while true; do curl -s -o /dev/null -w "%{http_code}\n" https://app...; sleep 0.2; done`) et ne doit montrer aucune erreur.

## À retenir pour la soutenance

Enchaîne en direct : déploiement d'une v2 saine (rollout complet, ancienne version remplacée), puis déploiement d'une v2 volontairement cassée (rollout bloqué, ancienne version continue de servir, `curl` continu sans interruption), puis rollback. C'est littéralement le script de démonstration attendu par le sujet.
