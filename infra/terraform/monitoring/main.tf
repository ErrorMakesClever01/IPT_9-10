# Layer "monitoring": Prometheus and Grafana for the four services. Apply after ../eks and ../addons.
# Its own layer, so a problem with monitoring can never stop the shop from starting.
# It makes nothing in AWS outside the cluster (no load balancer, no disk), so it disappears together with the cluster.
# At the next start Terraform sees that the releases are gone and installs them again.

# 1. The standard package: Prometheus (collects), Grafana (shows), the operator that manages them,
#    kube-state-metrics (copies, restarts) and node-exporter (CPU and memory of each node).
resource "helm_release" "stack" {
  name             = "monitoring"
  repository       = "oci://ghcr.io/prometheus-community/charts"
  chart            = "kube-prometheus-stack"
  version          = "97.3.1" # fixed version: upgrades are a reviewed change, never automatic
  namespace        = "monitoring"
  create_namespace = true
  timeout          = 600
  values           = [file("${path.module}/values/stack.yaml")]
}

# 2. The "visitor": opens /health of every service every 30 seconds and measures the answer.
resource "helm_release" "blackbox" {
  name       = "blackbox"
  repository = "oci://ghcr.io/prometheus-community/charts"
  chart      = "prometheus-blackbox-exporter"
  version    = "13.0.1"
  namespace  = "monitoring"
  values     = [file("${path.module}/values/blackbox.yaml")]
  depends_on = [helm_release.stack]
}

# 3. Our own part: what to check for each service, the dashboards and the alarm rules (../../../k8s/monitoring).
locals {
  strata_chart = "${path.module}/../../../k8s/monitoring"
}

resource "helm_release" "strata" {
  name      = "strata-monitoring"
  chart     = local.strata_chart
  namespace = "monitoring"
  # Terraform doesn't look inside a local chart. This fingerprint changes with any file, so an edited dashboard is a visible change in the plan.
  values     = [yamlencode({ filesFingerprint = sha1(join("", [for f in sort(fileset(local.strata_chart, "**")) : filesha1("${local.strata_chart}/${f}")])) })]
  depends_on = [helm_release.stack, helm_release.blackbox]
}
