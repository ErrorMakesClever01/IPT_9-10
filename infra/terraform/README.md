# infra/terraform: STRATA on AWS (EKS + RDS + ECR)

Design: `aws-k8s-terraform-architecture.md` in the docs site. **Nothing here has been applied.**
EKS (~USD 0.10/h), the NAT gateway (~USD 0.05/h) and t3.medium nodes are **not free tier**: run
`terraform destroy` after every practice session.

```text
infra/terraform/
├── bootstrap/        # run ONCE (local state): S3 state bucket + DynamoDB lock table
├── modules/
│   ├── vpc/          # VPC 10.0.0.0/16, 2 public + 2 private + 2 DB subnets, IGW, NAT, route tables, ALB subnet tags
│   ├── eks/          # cluster (access entries), managed node group t3.medium, core add-ons, OIDC provider for IRSA
│   ├── rds/          # PostgreSQL 16 db.t3.micro, strata_db, SG: 5432 only from EKS nodes, password in Secrets Manager
│   ├── ecr/          # strata/gateway|user|product|order, scan on push, keep last 10 images
│   └── iam/          # Jenkins role (ECR push, EKS deploy in "strata"), IRSA roles: LB controller, External Secrets, Fluent Bit
└── envs/dev/         # backend.tf, versions.tf, providers.tf, main.tf (modules), addons.tf (Helm), tfvars, outputs
```

Placeholders to fill: `<ACCOUNT_ID>` in `envs/dev/backend.tf`, your IP in `eks_public_access_cidrs`
(`terraform.tfvars`). Region defaults to `ap-south-1`. No secrets are stored in any file.

## Check it without creating anything (free)

```bash
cd infra/terraform
terraform fmt -recursive -check            # formatting
cd envs/dev
terraform init -backend=false              # download providers, skip the S3 backend
terraform validate                         # syntax + types: "Success! The configuration is valid."
```

`terraform plan` needs AWS credentials and the S3 bucket, but still creates nothing.

## Full run (costs money)

```bash
# 1. state bucket + lock table (once)
cd infra/terraform/bootstrap && terraform init && terraform apply
# 2. platform
cd ../envs/dev
terraform init                             # now uses the S3 backend
terraform plan -out=tfplan
terraform apply tfplan                     # ~15-20 min, EKS is the slow part
$(terraform output -raw kubeconfig_command)
kubectl get nodes
```

### 3. Put each service's DB password in Secrets Manager

```bash
aws secretsmanager put-secret-value --secret-id strata/product-db \
  --secret-string '{"username":"product_svc","password":"<choose-a-password>"}'
# same for strata/user-db (user_svc) and strata/order-db (order_svc)
```

### 4. Create the service logins + schemas in RDS (once)

RDS is private, so run psql from a pod inside the cluster. Admin password: Secrets Manager, `terraform output rds_master_secret_arn`.

```bash
kubectl -n strata run psql --rm -it --image=postgres:16-alpine -- \
  psql "host=<rds_endpoint> dbname=strata_db user=strata_admin sslmode=require"
```
```sql
-- repeat for user_svc and order_svc with the passwords from step 3
CREATE ROLE product_svc LOGIN PASSWORD '<same-as-secrets-manager>';
CREATE SCHEMA product_svc AUTHORIZATION product_svc;
ALTER ROLE product_svc SET search_path = product_svc;
REVOKE ALL ON SCHEMA public FROM PUBLIC;
```
Then run each service's table script (`services/<svc>/db/init/*.sql`) as that service's login.

### 5. Deploy the app: see `k8s/README.md`

### 6. Clean up

```bash
kubectl delete -k k8s/overlays/dev         # removes the ALB first (made by the controller, not Terraform)
cd infra/terraform/envs/dev && terraform destroy
```
