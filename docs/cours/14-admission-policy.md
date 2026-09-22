# 14 — ValidatingAdmissionPolicy (CEL) ⚠ imposé

## Pourquoi ce chapitre

Le sujet impose une politique d'admission **native** (pas un webhook externe type OPA Gatekeeper ou Kyverno), basée sur `ValidatingAdmissionPolicy` et CEL. C'est un des 4 points explicitement vérifiés en démo live ("evidence that... the admission policy are enforced"), avec un critère concret dans le cadrage : "une ressource non conforme est rejetée par la politique d'admission".

## Où ça se situe dans le cycle de vie d'une requête

Quand tu fais `kubectl apply`, la requête traverse plusieurs étapes dans l'apiserver :

1. **Authentication** — qui es-tu ? (chapitre 15, OIDC)
2. **Authorization** — as-tu le droit de faire cette action ? (RBAC)
3. **Admission control** — la ressource elle-même est-elle valide/conforme ?
   - **Mutating** admission — peut modifier l'objet (pas demandé ici).
   - **Validating** admission — accepte ou rejette, sans modifier.
4. Persistance dans etcd.

`ValidatingAdmissionPolicy` (stable depuis Kubernetes 1.30) est une alternative **native à l'apiserver** aux webhooks d'admission (`ValidatingWebhookConfiguration`) utilisés par OPA Gatekeeper/Kyverno : les règles sont évaluées directement par l'apiserver via **CEL (Common Expression Language)**, sans composant externe à déployer ni latence réseau d'un webhook.

## CEL en bref

CEL est un langage d'expression compact, sûr (pas de boucles, pas d'effets de bord), utilisé pour écrire des conditions sur les objets Kubernetes :

- `object` — l'objet soumis (après défaults, avant persistance) ;
- `oldObject` — l'objet précédent, pour les updates ;
- `request` — métadonnées de la requête (opération, utilisateur...).

## Deux objets à connaître

### `ValidatingAdmissionPolicy` — la règle

```yaml
apiVersion: admissionregistration.k8s.io/v1
kind: ValidatingAdmissionPolicy
metadata:
  name: require-resource-limits
spec:
  failurePolicy: Fail
  matchConstraints:
    resourceRules:
      - apiGroups: ["apps"]
        apiVersions: ["v1"]
        operations: ["CREATE", "UPDATE"]
        resources: ["deployments"]
  validations:
    - expression: >
        object.spec.template.spec.containers.all(c,
          has(c.resources.limits) && has(c.resources.requests))
      message: "Chaque conteneur doit définir resources.requests et resources.limits."
```

### `ValidatingAdmissionPolicyBinding` — l'activation (à quel scope ça s'applique)

```yaml
apiVersion: admissionregistration.k8s.io/v1
kind: ValidatingAdmissionPolicyBinding
metadata:
  name: require-resource-limits-binding
spec:
  policyName: require-resource-limits
  validationActions: ["Deny"]     # ou "Warn"/"Audit" pour tester sans bloquer
  matchResources:
    namespaceSelector: {}          # tous les namespaces, ou filtré
```

La séparation Policy/Binding permet de définir la règle une fois et de l'activer sélectivement (par namespace, par label) — utile pour exclure `kube-system` par exemple.

## Exemples de règles pertinentes pour ce projet

1. **Resources obligatoires** (exemple ci-dessus) — directement lié au chapitre 01 best practices.
2. **Labels obligatoires** :

```yaml
expression: >
  has(object.metadata.labels['app.kubernetes.io/name']) &&
  has(object.metadata.labels['app.kubernetes.io/part-of'])
message: "Les labels app.kubernetes.io/name et app.kubernetes.io/part-of sont obligatoires."
```

3. **Registre d'image autorisé** (lien avec chapitre 13) :

```yaml
expression: >
  object.spec.template.spec.containers.all(c,
    c.image.startsWith('<registre-prive>/'))
message: "Seules les images du registre privé autorisé sont acceptées."
```

## `validationActions` : Deny vs Warn vs Audit

- `Deny` — bloque réellement la requête (c'est ce qu'il faut pour la démo "une ressource non conforme est rejetée").
- `Warn` — laisse passer mais renvoie un avertissement au client (`kubectl` l'affiche).
- `Audit` — n'affecte pas le résultat, juste tracé dans les logs d'audit de l'apiserver.

Pour la démo, teste d'abord en `Warn`/`Audit` pour valider ta règle sans risquer de bloquer un déploiement légitime en plein développement, puis passe en `Deny` une fois validée.

## Vérification / démo

```bash
kubectl apply -f deployment-sans-limits.yaml
# → Error from server: ValidatingAdmissionPolicy 'require-resource-limits' denied request: ...
```

C'est exactement la preuve concrète attendue en soutenance : montrer un `kubectl apply` explicitement rejeté, avec le message d'erreur de la policy.

## Points de vigilance

- `ValidatingAdmissionPolicy` nécessite Kubernetes ≥ 1.28 (beta) ou ≥ 1.30 (stable/GA) — vérifie la version installée par Ansible/kubeadm.
- Écris des règles testées isolément (`Audit` d'abord) avant de les combiner en `Deny`, pour ne pas te bloquer toi-même en pleine démo GitOps.
- Attention à ne pas bloquer les composants d'infra eux-mêmes (Prometheus, ArgoCD...) si la règle est trop large — utilise `matchResources.namespaceSelector` pour cibler précisément le périmètre applicatif si besoin.

## À retenir pour la soutenance

Prépare un `kubectl apply` en direct d'une ressource volontairement non conforme (sans limits, ou avec une image hors registre), et montre le rejet explicite par la policy — c'est un des 4 points de preuve exigés du sujet.
