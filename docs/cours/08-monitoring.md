# 08 — Monitoring : kube-prometheus-stack / VictoriaMetrics

## Pourquoi ce chapitre

Le sujet demande une stack de monitoring qui **collecte, visualise et alerte** sur les métriques système et applicatives. C'est un jalon dédié (J5), avec un critère précis à démontrer : "une alerte test peut être déclenchée".

## Les trois briques d'une stack de monitoring

1. **Collecte** : scrape régulier de métriques exposées au format Prometheus (endpoint `/metrics`) — via des exporters (node-exporter pour les métriques système, kube-state-metrics pour l'état des objets K8s) et l'instrumentation propre de l'application.
2. **Stockage** : une base de séries temporelles (TSDB).
3. **Visualisation + alerte** : Grafana pour les dashboards, Alertmanager (ou équivalent) pour router/notifier les alertes.

## Option A — kube-prometheus-stack (Prometheus Operator)

- Le standard de facto. Chart Helm qui installe : Prometheus Operator, Prometheus, Alertmanager, Grafana, node-exporter, kube-state-metrics, et des dashboards/règles d'alerte préconfigurés.
- Introduit des CRDs qui rendent la configuration déclarative :
  - `ServiceMonitor` / `PodMonitor` — déclarent quoi scraper (ciblage par labels de Service/Pod) ;
  - `PrometheusRule` — déclare des règles d'alerte en PromQL.
- Très riche par défaut (dashboards cluster déjà prêts), mais plus lourd en ressources — attention avec seulement 3 petits nœuds.

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm install kube-prometheus prometheus-community/kube-prometheus-stack \
  -n monitoring --create-namespace
```

## Option B — VictoriaMetrics (stack)

- Alternative compatible Prometheus (même modèle de données, PromQL), réputée plus légère en CPU/RAM et plus performante en stockage à long terme.
- `VictoriaMetrics Operator` fournit des CRDs équivalentes (`VMServiceScrape`, `VMRule`...) largement calquées sur celles de Prometheus Operator, ce qui facilite la migration/comparaison.
- Bon choix si les ressources du cluster (3 nœuds AWS partagés) sont un facteur limitant.

## Comment choisir

| Critère | kube-prometheus-stack | VictoriaMetrics |
| --- | --- | --- |
| Écosystème / doc / exemples | Très large (standard) | Bon, en croissance |
| Consommation ressources | Plus élevée | Plus légère |
| Richesse des dashboards par défaut | Très riche | Correcte, plus manuelle |
| Compatibilité PromQL | Native | Compatible |

Sur un lab à 3 nœuds modestes, "VictoriaMetrics pour son empreinte ressources réduite" est un argument fort et facile à justifier. "kube-prometheus-stack pour sa richesse et sa communauté" l'est tout autant si les ressources suffisent.

## ServiceMonitor : exemple

```yaml
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: myapp
  labels:
    release: kube-prometheus
spec:
  selector:
    matchLabels:
      app.kubernetes.io/name: myapp
  endpoints:
    - port: metrics
      interval: 30s
```

## Règle d'alerte : exemple

```yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: myapp-alerts
spec:
  groups:
    - name: myapp
      rules:
        - alert: HighErrorRate
          expr: rate(http_requests_total{status=~"5.."}[5m]) > 0.05
          for: 5m
          labels:
            severity: warning
          annotations:
            summary: "Taux d'erreur 5xx élevé sur myapp"
```

## Ce qu'il faut couvrir

- Métriques **système** : CPU/RAM des nœuds et pods (node-exporter, kube-state-metrics, cAdvisor via kubelet).
- Métriques **applicatives** : au minimum le taux de requêtes/erreurs/latence de l'application convertie (chapitre 11) — sinon la stack ne "monitor" que l'infra, pas l'app comme demandé.
- Une **alerte fonctionnelle démontrable** — pas juste une règle qui existe dans un YAML, mais un test réel (ex. couper le service et observer l'alerte passer `firing`).

## Bonus lié (chapitre 17)

Le sujet propose en bonus la protection de Prometheus/Grafana via `kube-rbac-proxy` (multi-tenancy et authentification) — à envisager une fois le socle stable.

## À retenir pour la soutenance

Prépare un scénario simple : provoquer volontairement une condition d'alerte (charge, erreur, pod down) et montrer, en direct, l'alerte passer de `pending` à `firing`, visible à la fois dans Prometheus/Alertmanager et dans un dashboard Grafana.
