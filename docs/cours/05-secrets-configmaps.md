# 05 — Secrets, ConfigMaps, Sealed Secrets / External Secrets

## Pourquoi ce chapitre

Le sujet impose : données sensibles dans des `Secret`, tout le reste dans des `ConfigMap`, **aucun secret en clair commité dans Git**, via Sealed Secrets ou External Secrets. C'est un critère de best practice explicite, et le cadrage en fait un risque suivi (§15 : "Secrets committés en clair").

## Secret vs ConfigMap

| | ConfigMap | Secret |
| --- | --- | --- |
| Contenu | Config non sensible (URLs, flags, fichiers de conf) | Données sensibles (mots de passe, tokens, clés privées) |
| Encodage | Texte brut | Base64 (⚠ **ce n'est pas du chiffrement**, juste un encodage) |
| Stockage etcd | Non chiffré par défaut | Non chiffré par défaut sauf `EncryptionConfiguration` activée sur l'apiserver |
| Montage | Volume ou variable d'env | Volume ou variable d'env |

Un `Secret` natif Kubernetes n'est donc **pas** un coffre-fort en soi : sa valeur ajoutée principale est la convention (RBAC dédié, non affiché par `kubectl get -o yaml` sans `-o json`... en fait si, juste en base64) et l'intégration avec l'écosystème (types typés `kubernetes.io/tls`, `kubernetes.io/dockerconfigjson`).

## Le vrai problème : GitOps + secrets

En GitOps, tout ce qui est déployé vit dans Git. Or committer un `Secret` en clair (même base64, qui se décode en une commande) dans un repo Git est une fuite de données. Deux solutions standards :

### Option A — Sealed Secrets (Bitnami)

- Un contrôleur tourne dans le cluster avec une paire de clés asymétriques.
- En local, tu chiffres ton `Secret` avec `kubeseal` (CLI) en utilisant la clé **publique** du contrôleur → tu obtiens un `SealedSecret`, chiffré, committable sans risque.
- Une fois appliqué au cluster, le contrôleur le déchiffre avec sa clé **privée** et crée le `Secret` réel.
- Avantage : simple, pas de dépendance externe, tout reste dans le cluster.
- Inconvénient : si tu perds la clé privée du contrôleur (ex. reconstruction complète du cluster), tous les `SealedSecret` existants deviennent illisibles — il faut sauvegarder cette clé séparément, ou ré-chiffrer.

```bash
kubectl create secret generic db-creds --dry-run=client \
  --from-literal=password=supersecret -o yaml | \
  kubeseal --format yaml > sealed-db-creds.yaml
```

### Option B — External Secrets Operator (ESO)

- Le vrai secret vit **en dehors** de Kubernetes (AWS Secrets Manager, Vault, SSM Parameter Store...).
- Une ressource `ExternalSecret` déclare "je veux ce secret externe, synchronise-le vers un `Secret` Kubernetes".
- Un `SecretStore`/`ClusterSecretStore` définit comment s'authentifier au backend externe.
- Avantage : source de vérité externe, rotation facilitée, cohérent avec un existant AWS.
- Inconvénient : dépendance à un service externe (ici, ça pourrait être AWS Secrets Manager ou SSM Parameter Store, disponibles nativement puisque tu es déjà sur AWS) + configuration IAM à gérer.

### Comment choisir

| Critère | Sealed Secrets | External Secrets |
| --- | --- | --- |
| Dépendance externe | Aucune | AWS Secrets Manager / Vault / SSM |
| Simplicité de mise en place | Très simple | Plus de configuration (IAM, IRSA ou clés d'accès) |
| Reconstruction du cluster | Nécessite de sauvegarder la clé privée | Rien à perdre côté cluster, tout est externe |
| Cohérence avec l'infra AWS fournie | Neutre | Bon argument si accès IAM disponible |

Avec un cluster reconstruit régulièrement (contrainte du sujet — reproductibilité Ansible), **External Secrets** a un argument fort : pas de clé de déchiffrement à sauvegarder/régénérer à chaque rebuild. Mais Sealed Secrets reste largement suffisant et plus rapide à mettre en place pour un projet de cette taille — à justifier selon ton contexte réel d'accès AWS.

## Bonnes pratiques associées

- Sépare toujours : `ConfigMap` pour la config, `Secret` pour tout ce qui doit rester confidentiel (mots de passe DB, clients OIDC, tokens de registre).
- Monte les secrets en volume plutôt qu'en variable d'environnement quand c'est possible (moins de risque de fuite dans les logs/`kubectl describe`).
- Active si possible le chiffrement au repos d'etcd (`EncryptionConfiguration`) — bonus de robustesse, pas explicitement demandé mais cohérent avec l'esprit "best practices".
- N'oublie jamais `.gitignore` sur tes fichiers `Secret` bruts locaux avant chiffrement.

## À retenir pour la soutenance

Montre un fichier Git contenant un `SealedSecret`/`ExternalSecret` (jamais un `Secret` en clair), et explique le flux complet : où vit le vrai secret, comment il arrive dans le cluster, ce qui se passe si le cluster est détruit et reconstruit.
