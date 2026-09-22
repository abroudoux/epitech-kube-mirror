# 17 — Bonus : RBAC, kube-rbac-proxy, sécurité Helm, réseau

## Pourquoi ce chapitre

Les bonus ne s'engagent qu'après validation complète du socle obligatoire (cadrage §16, §12 : "les bonus ne sont engagés qu'après validation du socle obligatoire"). Ce chapitre regroupe les bonus listés par le sujet, du plus rentable au plus coûteux en temps.

## RBAC fin (fine-grained access permissions)

Le RBAC Kubernetes définit **qui peut faire quoi** sur quelles ressources — c'est l'étape d'**autorisation**, complémentaire de l'authentification OIDC (chapitre 15).

- `Role`/`ClusterRole` : liste de permissions (verbes : `get`, `list`, `watch`, `create`, `update`, `delete` sur des `resources`).
- `RoleBinding`/`ClusterRoleBinding` : associe un `Role`/`ClusterRole` à des `subjects` (utilisateurs, groupes, ServiceAccounts).

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: platform-viewer
rules:
  - apiGroups: ["", "apps"]
    resources: ["pods", "deployments", "services"]
    verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: platform-viewers-binding
subjects:
  - kind: Group
    name: viewers            # groupe issu du claim OIDC "groups" (chapitre 15)
    apiGroup: rbac.authorization.k8s.io
roleRef:
  kind: ClusterRole
  name: platform-viewer
  apiGroup: rbac.authorization.k8s.io
```

Le lien avec Dex/Keycloak (chapitre 15) est direct : les groupes définis dans Keycloak, propagés via le claim OIDC `groups`, deviennent le `subject` des `RoleBinding` — c'est ce qui transforme "authentifié" en "autorisé à faire X".

Principe à respecter : **least privilege** — jamais de `cluster-admin` pour un outil ou un utilisateur qui n'en a pas besoin (le dashboard, notamment, cf. chapitre 07).

## `kube-rbac-proxy` pour Prometheus et Loki

Par défaut, les endpoints `/metrics` de Prometheus et l'API de Loki n'ont pas d'authentification propre. `kube-rbac-proxy` est un sidecar qui s'intercale devant ces endpoints et délègue l'autorisation au RBAC Kubernetes natif (via `SubjectAccessReview`) : un utilisateur doit avoir la permission RBAC adéquate pour interroger les métriques/logs d'un namespace donné.

```yaml
containers:
  - name: kube-rbac-proxy
    image: quay.io/brancz/kube-rbac-proxy:v0.18.0
    args:
      - --secure-listen-address=0.0.0.0:8443
      - --upstream=http://127.0.0.1:9090/   # Prometheus en local
    ports:
      - containerPort: 8443
```

Combiné à OIDC (chapitre 15), ça donne une vraie **multi-tenancy** : chaque équipe/utilisateur ne voit que les métriques/logs de son périmètre RBAC.

## Évaluation de la sécurité des artefacts Helm

- **Scan de vulnérabilités** des images référencées par le chart (Trivy, Grype) — intégrable en CI avant publication sur le registre privé (chapitre 13).
- **Lint de sécurité du chart** : `helm lint`, ou des outils dédiés (`kube-score`, `Checkov`, `Kubesec`) qui détectent les manques (pas de `securityContext`, conteneur root, capacités Linux excessives...).
- Bonnes pratiques à vérifier : `runAsNonRoot: true`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`.

```yaml
securityContext:
  runAsNonRoot: true
  readOnlyRootFilesystem: true
  allowPrivilegeEscalation: false
  capabilities:
    drop: ["ALL"]
```

## Renforcement réseau (NetworkPolicy)

Par défaut, tous les pods peuvent communiquer entre eux sans restriction. Une `NetworkPolicy` (supportée par le CNI choisi — Calico ou Cilium l'implémentent bien, Flannel basique non) restreint les flux :

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: db-allow-app-only
spec:
  podSelector:
    matchLabels: { app.kubernetes.io/component: database }
  policyTypes: ["Ingress"]
  ingress:
    - from:
        - podSelector:
            matchLabels: { app.kubernetes.io/component: backend }
      ports:
        - port: 5432
```

Ici, la base de données n'accepte du trafic que depuis les pods backend — pas depuis n'importe quel pod du cluster (ex. un pod monitoring compromis). Attention : le sujet note que ce bonus est "subject to the limitations of the existing infrastructure" — vérifie d'abord que ton CNI choisi (chapitre 02) supporte réellement les `NetworkPolicy` avant de t'engager dessus.

## Images Docker légères

- Utiliser des images de base minimales (`alpine`, `distroless`, `scratch` pour un binaire statique).
- Build multi-stage : compiler dans une image lourde, copier uniquement l'artefact final dans une image finale minimale.
- Bénéfices : surface d'attaque réduite, démarrage plus rapide, moins de bande passante pour le pull depuis le registre privé.

## Zéro-downtime (preuve active)

Complète le chapitre 16 : au lieu de juste configurer un rollout sûr, **prouve-le** avec un test de charge continu pendant le déploiement (aucune requête en erreur) — un simple script `curl` en boucle enregistrant les codes de réponse suffit, pas besoin d'un outil de load-testing complexe pour ce projet.

## Documentation du processus de mise à niveau du cluster

- Procédure de **drain** avant maintenance : `kubectl cordon <node>` puis `kubectl drain <node> --ignore-daemonsets`.
- Mise à jour de version Kubernetes nœud par nœud (`kubeadm upgrade`), en commençant par le control plane puis les workers un par un, en revalidant l'état `Ready` entre chaque étape.
- Mise à jour des composants applicatifs (charts Helm, opérateurs) via un changement de version dans le repo GitOps, laissé à l'opérateur (chapitre 10).

## Comment prioriser les bonus dans le temps restant

1. RBAC fin — impact direct et cohérent avec ce qui est déjà en place (OIDC, groupes).
2. Zéro-downtime démontré — extension naturelle du chapitre 16, peu coûteuse.
3. Images légères + `securityContext` durci — gains rapides, peu de risque de régression.
4. `kube-rbac-proxy` sur Prometheus/Loki — plus de configuration, mais bon retour en soutenance.
5. NetworkPolicy et scan Helm — plus coûteux/incertains selon le CNI et le temps disponible.

## À retenir pour la soutenance

Ne présente un bonus que s'il est **réellement démontrable** — un bonus à moitié fait qui échoue en live coûte plus cher qu'un socle obligatoire solide et bien maîtrisé.
