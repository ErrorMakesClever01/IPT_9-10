# Monitoring (namespace `monitoring`)

Prometheus, Grafana and Alertmanager come from the `kube-prometheus-stack` Helm chart, installed by
Terraform (`infra/terraform/envs/dev/addons.tf`). Nothing to apply by hand except the ServiceMonitor.

| Step | Command | What it does |
|---|---|---|
| 1 | `kubectl apply -f k8s/monitoring/product-servicemonitor.yaml` | Prometheus starts scraping product `/metrics` |
| 2 | `kubectl -n monitoring port-forward svc/kube-prometheus-stack-prometheus 9090` | Prometheus UI on http://localhost:9090 (Status > Targets: `strata/product` should be UP) |
| 3 | `kubectl -n monitoring get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' \| base64 -d` | Grafana admin password |
| 4 | `kubectl -n monitoring port-forward svc/kube-prometheus-stack-grafana 3000:80` | Grafana on http://localhost:3000 (user `admin`) |

Useful PromQL for the product service (names from `product-metrics/src/server.js`, adjust if yours differ):

```promql
up{namespace="strata", service="product"}                       # 1 = scrape works
sum(rate(http_requests_total{service="product"}[5m])) by (route)  # requests per second per route
```

The NetworkPolicy in `k8s/base/networkpolicy.yaml` already lets the `monitoring` namespace reach product on 3002.
