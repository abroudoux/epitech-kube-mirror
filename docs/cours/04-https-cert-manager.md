# 04 — HTTPS avec cert-manager et Let's Encrypt ⚠ imposé

## Pourquoi ce chapitre

"Serve all exposed endpoints over HTTPS (TLS via cert-manager and Let's Encrypt)" est une exigence imposée du sujet, et c'est un des 4 points vérifiés explicitement en démo live ("evidence that authentication (OIDC), HTTPS and the admission policy are enforced").

## Rôle de cert-manager

cert-manager est un opérateur Kubernetes qui automatise tout le cycle de vie des certificats TLS :

- il surveille des ressources `Certificate` (ou des annotations sur `Ingress`) ;
- il dialogue avec une autorité de certification (ici Let's Encrypt) via le protocole **ACME** ;
- il résout le challenge de validation de domaine ;
- il stocke le certificat émis dans un `Secret` Kubernetes de type `kubernetes.io/tls` ;
- il **renouvelle automatiquement** avant expiration (les certs Let's Encrypt durent 90 jours).

## Objets clés

- `ClusterIssuer` (ou `Issuer` si namespacé) : décrit comment obtenir un certificat — quel serveur ACME, quel type de challenge.
- `Certificate` : demande explicite d'un certificat pour un ou plusieurs hostnames (généré automatiquement si tu utilises l'annotation sur l'Ingress).

## Type de challenge ACME : HTTP-01 vs DNS-01

- **HTTP-01** : Let's Encrypt fait une requête HTTP sur `http://<domaine>/.well-known/acme-challenge/...`. Nécessite que le port 80 soit accessible publiquement — c'est le cas ici (NodePort exposé sur l'IP publique de `kube-1`). **C'est l'option la plus simple pour ce lab.**
- **DNS-01** : nécessite de pouvoir créer un enregistrement TXT sur le domaine — impossible ici puisque tu ne contrôles pas la zone DNS de `sslip.io`. **À écarter.**

→ Choix quasi imposé par le contexte : **HTTP-01**.

## Exemple de ClusterIssuer (HTTP-01)

```yaml
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-prod
spec:
  acme:
    server: https://acme-v02.api.letsencrypt.org/directory
    email: <email-equipe>
    privateKeySecretRef:
      name: letsencrypt-prod-key
    solvers:
      - http01:
          ingress:
            ingressClassName: nginx   # ou gatewayHTTPRoute pour Gateway API
```

Pense à un `ClusterIssuer` de staging (`https://acme-staging-v02.api.letsencrypt.org/directory`) pendant les tests : Let's Encrypt applique un **rate limit strict** en production (5 certificats dupliqués/semaine par domaine) — tester en boucle sur le endpoint prod te fera bannir temporairement.

## Utilisation sur un Ingress

```yaml
metadata:
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod
spec:
  tls:
    - hosts: ["app.<ip>.sslip.io"]
      secretName: app-tls
```

Avec Gateway API, l'équivalent se fait via une annotation sur le `Gateway` et un `listener` TLS pointant vers le `Secret` généré.

## Vérifications

```bash
kubectl get certificate -A
kubectl describe certificate app-tls -n <ns>     # état Ready=True attendu
kubectl get challenges -A                          # en cas de blocage
curl -vI https://app.<ip>.sslip.io                # vérifie la chaîne de certification
```

## Points de vigilance

- Le renouvellement dépend de l'accessibilité continue du port 80 — si tu changes ton Ingress Controller ou son NodePort, vérifie que HTTP-01 fonctionne toujours.
- L'arrêt nocturne des VMs ne pose pas de problème tant que l'IP publique de `kube-1` reste stable (garanti par le lab) — les certs survivent dans les Secrets et sont simplement réutilisés au redémarrage.
- Redirige systématiquement HTTP → HTTPS (option standard des Ingress Controllers) pour que "tous les endpoints exposés" soient réellement servis en HTTPS, pas juste accessibles en HTTPS.

## À retenir pour la soutenance

Sois capable de montrer un certificat valide dans le navigateur (cadenas, chaîne Let's Encrypt) sur au moins un outil et sur l'application, et d'expliquer pourquoi HTTP-01 est le seul challenge viable ici.
