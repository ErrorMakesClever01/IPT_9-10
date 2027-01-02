# Monitoring: Prometheus and Grafana for every service

**Prometheus** asks every service for its numbers every 30 seconds and stores them. **Grafana** draws them. There is one of each for the whole cluster, and every service has its own dashboard.

```
gateway, product, user, order
   |  /health of each service      <- blackbox exporter ("visitor")
   |  copies, restarts             <- kube-state-metrics
   |  CPU, memory of each pod      <- kubelet, already on every node
   |  CPU, memory of each node     <- node-exporter, one per node
   |  /metrics (only product)      <- requests, errors, speed
   v
Prometheus  ->  Grafana  ->  private connection  ->  your browser
```

| Dashboard | Shows |
|---|---|
| STRATA overview | all four services, the whole shop, alarms, the nodes |
| Service: gateway / product / user / order | working or not, copies, restarts, version, answer time, CPU, memory, network |
| Service: product | also requests per second, errors and speed, because its code has `/metrics` |

## Install and open

In AWS CloudShell, in the repository folder, when the shop is live:

```bash
bash infra/scripts/monitoring.sh check     # reads only
bash infra/scripts/monitoring.sh install   # third node, then everything else
bash infra/scripts/monitoring.sh open      # file for your computer, and the Grafana password
```

Download `grafana-access.yaml` (CloudShell: Actions > Download file). On your computer, in PowerShell:

```powershell
kubectl --kubeconfig "$HOME\Downloads\grafana-access.yaml" port-forward svc/monitoring-grafana 3000:80   # keep this window open
```

Open http://localhost:3000, user `admin`. For Prometheus itself use `svc/monitoring-prometheus 9090:9090`. Delete the file when you are done; it stops working after 8 hours anyway.

## Why it is done this way (to say to the institute)

| Choice | Why |
|---|---|
| One Prometheus for all services, one dashboard per service | One place to look and compare. Four installations would need four times the memory and show the same. |
| `kube-prometheus-stack` | The package most companies use. The operator lets us write "check this service" as a small file in Git. |
| Third node | The shop uses 18 of the 22 pod places on two t3.small nodes. Monitoring needs 8 more, and an update needs one free place. Costs about $0.03 an hour. |
| Own Terraform layer | If monitoring fails, the shop still starts. |
| No public address | Grafana shows how the system is built. An open port is an open door, as on 30 December. Companies use a VPN or single sign-on; we use a private, encrypted connection through Kubernetes. |
| Login that can only open monitoring | The downloaded file can't read passwords of the shop or change anything, and ends after 8 hours. |
| Password made inside the cluster | The repository is public, so no password may be in it. |
| Dashboards as files | The cluster is deleted every evening. What was clicked in Grafana is lost, what is in Git comes back. |
| Data kept for 24 hours, no disk | The cluster lives one day. A company stores weeks of data on an EBS disk. |
| Fixed versions | An update is a reviewed change, never a surprise. |

## Change something

- **New service:** add one block in `values.yaml`. It gets the check, the alarms and the dashboard.
- **Dashboard:** edit it in Grafana, export it as JSON, and put it into `dashboards/`. In `service.json`, `__SERVICE__` stands for the name.
- **Requests, errors and speed for user and order:** add `prom-client` to the service as in `services/product/src/server.js`, deploy it, then set `metrics: true` in `values.yaml`.

## Remove only the monitoring

`terraform destroy` in `infra/terraform/monitoring`. The shop is not touched. To save the third node too, set `count = 2` in `infra/terraform/eks/variables.tf`, then plan and apply that layer.

The evening clean-up needs no change: everything here is inside the cluster and goes away with it.

## Later

Alarms by email or Slack (Alertmanager), an EBS disk for the data, and single sign-on for Grafana.
