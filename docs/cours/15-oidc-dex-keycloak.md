# 15 — Authentification OIDC via Dex + Keycloak ⚠ imposé

## Pourquoi ce chapitre

C'est probablement le point le plus délicat du projet. Le sujet impose : authentification OIDC **via Dex**, couvrant **tous les outils déployés** (Grafana, dashboard/Headlamp, ArgoCD, `kubectl`...) **et l'API Kubernetes**, contre un **identity provider que l'équipe déploie elle-même** (ex. Keycloak). Il n'y a pas d'annuaire fourni par le lab — l'IdP est un composant applicatif du cluster comme un autre. Le sujet insiste : "Plan for it early — it is dex's federation, and the coverage of every tool plus the Kubernetes API, that gets evaluated." C'est le critère d'évaluation principal de ce chapitre, pas juste "avoir un login qui marche quelque part".

## Pourquoi deux briques (Dex + Keycloak) et pas une seule ?

- **Keycloak** est l'**Identity Provider (IdP)** : il gère réellement les comptes utilisateurs, les mots de passe, les groupes/rôles, et parle OIDC/SAML nativement. C'est la "base annuaire" que le lab ne fournit pas.
- **Dex** est un **connecteur/fédérateur OIDC** : il ne gère pas de comptes lui-même, mais s'authentifie *auprès* d'un IdP en amont (ici Keycloak) et expose ensuite une interface OIDC standardisée que tous tes outils consomment.

Pourquoi ne pas connecter chaque outil directement à Keycloak ? Parce que le sujet impose explicitement Dex comme point de fédération central. En pratique, Dex a aussi un vrai avantage technique : il uniformise le protocole face à des outils qui ont des implémentations OIDC parfois capricieuses (kubectl notamment, via `oidc-login`), et centralise la configuration des clients OIDC en un seul endroit plutôt que de dupliquer la config Keycloak dans chaque outil.

```
Utilisateur → Outil (Grafana, ArgoCD, kubectl, dashboard, apiserver)
                 │  (OIDC)
                 ▼
                Dex  ──(connector OIDC)──▶  Keycloak (IdP, comptes/groupes)
```

## Concepts OIDC à maîtriser

- **Issuer** : l'URL qui identifie le fournisseur OIDC (ici, ton Dex — `https://dex.<ip>.sslip.io`).
- **Client** : chaque outil (Grafana, ArgoCD...) est déclaré comme un client OIDC avec un `client_id`/`client_secret` et une `redirect_uri`.
- **Scopes** : `openid`, `profile`, `email`, `groups` — `groups` est essentiel pour mapper des rôles RBAC (chapitre 17).
- **Flow Authorization Code** : le flow standard pour les apps web (Grafana, ArgoCD, dashboard) — redirection navigateur, code d'autorisation, échange contre un token.
- **ID Token** (JWT) : contient l'identité de l'utilisateur (`sub`, `email`, `groups`...), c'est lui que l'apiserver Kubernetes va vérifier.

## Déployer Keycloak dans le cluster

```bash
helm repo add bitnami https://charts.bitnami.com/bitnami
helm install keycloak bitnami/keycloak -n identity --create-namespace
```

Dans Keycloak :

1. Créer un **realm** dédié au projet.
2. Créer les **utilisateurs** de test et des **groupes** (ex. `platform-admins`, `viewers`) — ces groupes serviront de base au RBAC.
3. Créer un **client OIDC pour Dex** (Dex se comporte comme un client OIDC vis-à-vis de Keycloak).

## Configurer Dex comme connecteur

```yaml
issuer: https://dex.<ip>.sslip.io
storage:
  type: kubernetes
  config:
    inCluster: true
connectors:
  - type: oidc
    id: keycloak
    name: Keycloak
    config:
      issuer: https://keycloak.<ip>.sslip.io/realms/<realm>
      clientID: dex
      clientSecret: <secret>          # via Secret K8s, chapitre 05
      redirectURI: https://dex.<ip>.sslip.io/callback
      scopes: ["openid", "profile", "email", "groups"]
staticClients:
  - id: grafana
    secret: <secret-grafana>
    redirectURIs: ["https://grafana.<ip>.sslip.io/login/generic_oauth"]
  - id: argocd
    secret: <secret-argocd>
    redirectURIs: ["https://argocd.<ip>.sslip.io/auth/callback"]
  - id: kubernetes
    secret: <secret-kubectl>
    redirectURIs: ["http://localhost:8000"]   # kubectl utilise un flow local
```

Chaque outil connecté à Dex a un `staticClients` correspondant — c'est cette liste qui doit couvrir "tous les outils déployés" comme demandé.

## Couvrir l'API Kubernetes elle-même

C'est la partie la plus technique : l'apiserver doit être configuré pour accepter des tokens OIDC émis par Dex comme méthode d'authentification, en plus (ou à la place) des certificats clients classiques.

Flags de l'apiserver à passer (via kubeadm, dans `ClusterConfiguration` ou en argument statique) :

```yaml
--oidc-issuer-url=https://dex.<ip>.sslip.io
--oidc-client-id=kubernetes
--oidc-username-claim=email
--oidc-groups-claim=groups
--oidc-ca-file=/etc/kubernetes/pki/dex-ca.crt
```

Ansible doit injecter ces flags lors du `kubeadm init` (chapitre 02) — d'où l'avertissement du sujet "plan for it early" : ajouter l'OIDC après coup implique de retoucher la configuration du control plane.

Côté client, `kubectl` utilise le plugin `kubectl oidc-login` (ou `kubelogin`) pour obtenir un token via le navigateur et l'injecter dans le kubeconfig :

```yaml
users:
  - name: oidc-user
    user:
      exec:
        apiVersion: client.authentication.k8s.io/v1beta1
        command: kubectl
        args:
          - oidc-login
          - get-token
          - --oidc-issuer-url=https://dex.<ip>.sslip.io
          - --oidc-client-id=kubernetes
          - --oidc-client-secret=<secret>
```

L'authentification OIDC te dit **qui** est l'utilisateur ; ça ne donne aucun droit en soi — il faut ensuite du RBAC (`ClusterRoleBinding` sur des groupes OIDC) pour l'**autorisation** (chapitre 17).

## Couvrir chaque outil applicatif

Chaque outil a sa propre config OIDC (générique mais pas identique) :

- **Grafana** : `auth.generic_oauth` dans `grafana.ini`, avec mapping des `groups` vers des rôles Grafana (Admin/Editor/Viewer).
- **ArgoCD** : bloc `oidc.config` dans le `ConfigMap argocd-cm`, avec mapping RBAC ArgoCD (`argocd-rbac-cm`) basé sur les groupes.
- **Dashboard/Headlamp** : via `oauth2-proxy` en frontal (Dashboard) ou plugin OIDC natif (Headlamp, chapitre 07).

## Points de vigilance (les plus grands risques du projet, cf. cadrage §15)

- Concevoir **tôt** la liste complète des clients/redirect URIs (tous les sous-domaines `sslip.io` doivent être fixés avant de créer les clients Dex/Keycloak).
- Le CA de Dex doit être injecté proprement dans l'apiserver (`--oidc-ca-file`) si tu utilises un certificat auto-signé/Let's Encrypt intermédiaire spécifique.
- Documenter et tester la connexion `kubectl` OIDC en particulier — c'est souvent la partie la plus fragile à faire fonctionner (flow local callback, ports).
- Prévoir un compte de secours non-OIDC (kubeconfig admin classique) pour ne pas te retrouver totalement bloqué hors du cluster en cas de souci Dex/Keycloak pendant les tests.

## À retenir pour la soutenance

Montre une connexion complète OIDC sur **au moins 3 outils différents + kubectl + un `kubectl get pods` via un utilisateur authentifié OIDC (pas le kubeconfig admin)**, et un accès refusé à un utilisateur non autorisé. C'est explicitement listé comme un des 4 points de preuve attendus en démo live.
