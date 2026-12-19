# k8s/: STRATA app manifests

Terraform (`infra/terraform`) builds the **platform** (VPC, EKS, RDS, ECR, add-ons). This folder is the **app**,
applied with kubectl / Jenkins, so a code change never needs `terraform apply`.

```text
k8s/
├── base/                         # same in every environment
│   ├── namespace.yaml            # namespace "strata"
│   ├── configmap.yaml            # DB_HOST=db, DB_PORT, DB_NAME=strata_db, USER/PRODUCT_SERVICE_URL
│   ├── db-service.yaml           # "db" = ExternalName alias to the RDS hostname
│   ├── user.yaml                 # Deployment + Service + HPA, port 3001
│   ├── product.yaml              # Deployment + Service + HPA, port 3002 (+ /metrics annotations)
│   ├── order.yaml                # Deployment + Service + HPA, port 3003
│   ├── gateway.yaml              # nginx ConfigMap (k8s DNS names) + Deployment + Service + HPA, port 8080
│   ├── ingress.yaml              # ALB via AWS Load Balancer Controller -> gateway
│   ├── networkpolicy.yaml        # default deny + only the calls the app makes
│   ├── secrets.example.yaml      # placeholder Secrets for a local cluster (not applied by default)
│   └── kustomization.yaml
├── overlays/dev/                 # EKS dev: ECR images, RDS endpoint, External Secrets, smaller HPAs
├── monitoring/                   # ServiceMonitor for product /metrics + Prometheus/Grafana notes
└── basic/                        # LEARNING: plain Pod + Service per service, every line commented (namespace strata-basic)
```

Every Deployment: non-root user, read-only root filesystem, all Linux capabilities dropped,
CPU/memory requests and limits, readiness + liveness probes on `/health`, rolling update with no downtime.

## Try it without AWS (free)

```bash
kubectl kustomize k8s/base                                   # print the final YAML
kubectl kustomize k8s/overlays/dev                           # dev version with ECR images + RDS endpoint
kubectl apply -k k8s/overlays/dev --dry-run=client           # check it parses
kubeconform -summary -strict <(kubectl kustomize k8s/base)   # schema check, if you install kubeconform
```

## On EKS (after `terraform apply`)

```bash
aws eks update-kubeconfig --region ap-south-1 --name strata-eks
# 1. once: create each service's login + schema in RDS (see infra/terraform/README.md, step 4)
# 2. fill <ACCOUNT_ID> and the RDS endpoint in overlays/dev/kustomization.yaml
kubectl apply -k k8s/overlays/dev
kubectl -n strata get pods,svc,hpa,ingress                   # pods Running, ingress shows an ALB address
kubectl -n strata get externalsecret                         # STATUS SecretSynced
kubectl apply -f k8s/monitoring/product-servicemonitor.yaml
# Jenkins deploy stage:
kubectl -n strata set image deployment/product product=<ACCOUNT_ID>.dkr.ecr.ap-south-1.amazonaws.com/strata/product:v${BUILD_NUMBER}
kubectl -n strata rollout status deployment/product --timeout=120s
```
