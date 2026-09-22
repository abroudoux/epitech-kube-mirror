# 09 — Logging avec Loki ⚠ imposé

## Pourquoi ce chapitre

Loki est explicitement imposé (pas de "ou") pour la stack de logging. Le critère de validation associé (cadrage §10, jalon J5) : "les logs d'un pod peuvent être retrouvés" — via l'interface, pas juste `kubectl logs`.

## Pourquoi Loki (par rapport à un ELK/EFK classique)

Loki n'indexe **pas le contenu** des logs comme Elasticsearch — il indexe seulement les **labels** (namespace, pod, app...), un peu comme Prometheus indexe des métriques. Le contenu des logs est stocké en chunks compressés. Conséquence :

- beaucoup plus léger en ressources (CPU/RAM/stockage) qu'une stack ELK complète — pertinent sur un cluster à 3 petits nœuds ;
- requêtes via **LogQL**, un langage proche de PromQL ;
- s'intègre nativement à Grafana (déjà présent pour le monitoring, chapitre 08) comme source de données, offrant une UI unifiée métriques + logs.

## Architecture Loki

1. **Agent de collecte** sur chaque nœud (DaemonSet) qui lit les logs des conteneurs et les envoie à Loki :
   - **Promtail** — l'agent historique de Grafana Labs (en fin de vie, remplacé progressivement) ;
   - **Grafana Alloy** — le nouvel agent unifié (recommandé pour un déploiement récent), successeur de Promtail.
2. **Loki** — reçoit, indexe les labels, stocke les chunks.
3. **Grafana** — datasource Loki, exploration des logs via LogQL, corrélation avec les métriques (Explore).

## Installation (Helm)

```bash
helm repo add grafana https://grafana.github.io/helm-charts
helm install loki grafana/loki -n logging --create-namespace
helm install alloy grafana/alloy -n logging   # ou grafana/promtail
```

## Exemple de requête LogQL

```logql
{namespace="myapp", app="myapp"} |= "error"
```

Sélectionne par labels (`namespace`, `app`) puis filtre le texte des lignes contenant "error" — équivalent d'un `grep` distribué et indexé par label.

## Stockage des logs

- En développement/lab : stockage filesystem local à Loki (simple mais non persistant si le pod bouge sans PV).
- Pour un usage plus sérieux : backend objet (S3) — envisageable ici puisque tu es déjà sur AWS, mais pas obligatoire pour ce projet ; un PVC EFS (chapitre 06) suffit largement à assurer la persistance minimale attendue.

## Intégration avec Grafana

Ajoute Loki comme datasource dans Grafana (déjà déployé pour le monitoring) :

```yaml
apiVersion: 1
datasources:
  - name: Loki
    type: loki
    url: http://loki.logging.svc.cluster.local:3100
    access: proxy
```

Cela permet une seule UI (Grafana) pour métriques (Prometheus/VictoriaMetrics) **et** logs (Loki) — un vrai argument de cohérence de la stack à mentionner en soutenance.

## Bonus lié (chapitre 17)

Comme pour Prometheus, le sujet propose en bonus une protection multi-tenant de Loki via `kube-rbac-proxy`.

## À retenir pour la soutenance

Montre une recherche de logs par label + filtre texte dans Grafana/Explore pour un pod précis de l'application, en expliquant pourquoi Loki (indexation par labels) est plus économe qu'un ELK classique dans ce contexte de ressources limitées.
