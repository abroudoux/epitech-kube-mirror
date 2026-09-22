# 03 — Exposition : Ingress vs Gateway API

## Pourquoi ce chapitre

Le sujet impose d'exposer les applications et outils via **Ingress ou Gateway API**, atteignable en **NodePort** (pas de load balancer cloud), résolu via `sslip.io`/`nip.io` sur l'IP publique stable de `kube-1`. C'est la brique qui conditionne tout le reste (HTTPS, OIDC, dashboards) — à traiter tôt (cadrage §5).

## Deux approches possibles

### Option A — Ingress (API historique, la plus répandue)

- Ressource `Ingress` : règles de routage HTTP(S) par host/path vers des `Service`.
- Nécessite un **Ingress Controller** qui lit ces ressources et configure un reverse proxy :
  - **Nginx Ingress Controller** — le plus courant, très documenté, configuration par annotations.
  - **Traefik** — configuration native via CRD (`IngressRoute`), dashboard intégré, bonne intégration Let's Encrypt native (même si ici cert-manager est imposé).

### Option B — Gateway API (successeur, plus expressif)

- API standardisée en plusieurs objets : `GatewayClass` (le type d'implémentation), `Gateway` (le point d'écoute, ports/TLS), `HTTPRoute` (les règles de routage).
- Sépare mieux les responsabilités : l'infra (Gateway) vs les équipes applicatives (HTTPRoute), ce qui est aussi un argument pour justifier ton choix en séparant les périmètres infra/app.
- Implémentations possibles : **Traefik** (supporte les deux modes) ou **Envoy Gateway**.

## Comment choisir (et le justifier en soutenance)

| Critère | Ingress (Nginx) | Ingress (Traefik) | Gateway API |
| --- | --- | --- | --- |
| Maturité / doc | Très élevée | Élevée | Standard récent, moins d'exemples |
| Expressivité du routage | Correcte (annotations) | Bonne (CRD natives) | Très bonne (typed API) |
| Séparation infra/app | Faible | Moyenne | Native (Gateway vs HTTPRoute) |
| Intégration cert-manager | Standard (`Ingress` + annotation) | Standard | Standard (`Gateway` TLS) |
| Complexité à opérer | Faible | Moyenne | Moyenne à élevée |

Le sujet ne t'impose pas le choix, mais t'impose de le **justifier**. Un argument simple et solide : "Ingress Nginx car mature et bien documenté pour un premier cluster" ou "Gateway API car elle correspond mieux à notre séparation infra/app en GitOps".

## Exposition en NodePort + sslip.io

Contrainte forte du lab : pas de LoadBalancer cloud. L'Ingress Controller (ou la Gateway) doit donc être exposé via un `Service` de type `NodePort`, joignable sur l'IP publique stable de `kube-1`.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: ingress-nginx-controller
spec:
  type: NodePort
  ports:
    - name: http
      port: 80
      nodePort: 30080
    - name: https
      port: 443
      nodePort: 30443
  selector:
    app.kubernetes.io/name: ingress-nginx
```

`sslip.io` (ou `nip.io`) résout automatiquement `192-0-2-1.sslip.io` → `192.0.2.1` sans avoir besoin d'un DNS à configurer : tu construis tes hostnames à partir de l'IP publique de `kube-1`. C'est ce qui permet d'avoir des noms d'hôtes stables malgré l'absence de DNS dédié.

Exemple d'Ingress :

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: grafana
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod
spec:
  ingressClassName: nginx
  tls:
    - hosts: ["grafana.<ip-publique-avec-tirets>.sslip.io"]
      secretName: grafana-tls
  rules:
    - host: grafana.<ip-publique-avec-tirets>.sslip.io
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: grafana
                port:
                  number: 80
```

## Points de vigilance

- Le port NodePort par défaut de Kubernetes est limité à la plage 30000-32767 : mappe le 80/443 externe vers ces ports (sécurité groupe AWS déjà ouverte a priori, à vérifier).
- Chaque outil exposé (Grafana, dashboard, ArgoCD, Dex...) aura son propre sous-domaine `*.{ip}.sslip.io` — anticipe la liste complète, elle sert aussi de base à la fédération OIDC (chapitre 15).
- Le hostname change si l'IP publique de `kube-1` change — d'où l'importance que cette IP soit garantie stable par l'infra AWS fournie (cadrage §15).

## À retenir pour la soutenance

Explique clairement : pourquoi NodePort et pas LoadBalancer (contrainte de lab, pas de cloud LB dispo), comment sslip.io remplace un DNS, et pourquoi ton choix Ingress/Gateway + implémentation est justifié.
