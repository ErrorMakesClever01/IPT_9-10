# envs/dev/addons.tf: cluster add-ons installed with Helm.
# Terraform builds the PLATFORM (these add-ons). The APP (k8s/ folder) is deployed by Jenkins/kubectl.

# metrics-server: CPU/memory numbers for "kubectl top" and the HPAs
resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  namespace  = "kube-system"
  depends_on = [module.eks]
}

# AWS Load Balancer Controller: turns our Ingress into a real ALB
resource "helm_release" "aws_lb_controller" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  namespace  = "kube-system"
  values = [yamlencode({
    clusterName = module.eks.cluster_name
    region      = var.region
    vpcId       = module.vpc.vpc_id
    serviceAccount = {
      name        = "aws-load-balancer-controller"
      annotations = { "eks.amazonaws.com/role-arn" = module.iam.irsa_role_arns["aws-load-balancer-controller"] } # IRSA
    }
  })]
  depends_on = [module.eks]
}

# External Secrets Operator: copies Secrets Manager values into Kubernetes Secrets
resource "helm_release" "external_secrets" {
  name             = "external-secrets"
  repository       = "https://charts.external-secrets.io"
  chart            = "external-secrets"
  namespace        = "external-secrets"
  create_namespace = true
  values = [yamlencode({
    serviceAccount = {
      name        = "external-secrets"
      annotations = { "eks.amazonaws.com/role-arn" = module.iam.irsa_role_arns["external-secrets"] }
    }
  })]
  depends_on = [module.eks]
}

# Prometheus + Grafana + Alertmanager in the "monitoring" namespace.
# ServiceMonitors from ANY namespace are picked up (our product ServiceMonitor lives in "strata").
resource "helm_release" "kube_prometheus_stack" {
  name             = "kube-prometheus-stack"
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "kube-prometheus-stack"
  namespace        = "monitoring"
  create_namespace = true
  values = [yamlencode({
    prometheus = {
      prometheusSpec = {
        serviceMonitorSelectorNilUsesHelmValues = false # don't require the helm release label
        retention                               = "2d"
      }
    }
    grafana = {
      adminPassword = null # chart generates one; read it: kubectl -n monitoring get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d
    }
  })]
  depends_on = [module.eks]
}

# Fluent Bit: ships container logs to CloudWatch Logs (optional, turn off with enable_fluent_bit = false)
resource "helm_release" "fluent_bit" {
  count            = var.enable_fluent_bit ? 1 : 0
  name             = "aws-for-fluent-bit"
  repository       = "https://aws.github.io/eks-charts"
  chart            = "aws-for-fluent-bit"
  namespace        = "amazon-cloudwatch"
  create_namespace = true
  values = [yamlencode({
    serviceAccount = {
      name        = "fluent-bit"
      annotations = { "eks.amazonaws.com/role-arn" = module.iam.irsa_role_arns["fluent-bit"] }
    }
    cloudWatchLogs = {
      region       = var.region
      logGroupName = "/aws/eks/${module.eks.cluster_name}/containers"
    }
  })]
  depends_on = [module.eks]
}
