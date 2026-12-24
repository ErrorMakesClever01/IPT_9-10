# infra/terraform-simple: one folder per group

**EKS with one worker node**, in a VPC with **two public subnets and no NAT gateway**.
The app and its database run on that one node (see `k8s/simple`).

| Folder | Creates | Cost |
|---|---|---|
| `vpc/` | VPC 10.2.0.0/16, 2 public subnets (ap-south-1a, 1b), internet gateway, route table | free |
| `ecr/` | nothing: reads the 4 existing `strata/*` repos and prints their URLs | free |
| `eks/` | EKS 1.36 cluster `strata-simple-eks` + 1 `t3a.medium` node in the public subnets | **paid**: about USD 0.10/h + the node |

Each folder has its own state. `eks/` reads the subnet IDs from `../vpc/terraform.tfstate`, so run `vpc` first.

**Database safety:** Postgres has a ClusterIP Service (`db`), so only pods inside the cluster can reach it,
even though the node is in a public subnet.

**EKS is a second cluster** if you also made one by hand in vijay-vpc: applying `eks/` adds another bill.

```bash
cd infra/terraform-simple/vpc && terraform init && terraform apply
cd ../ecr && terraform init && terraform apply     # prints repo_urls, creates nothing
cd ../eks && terraform init && terraform apply     # ~15 min
aws eks update-kubeconfig --region ap-south-1 --name strata-simple-eks
kubectl get nodes                                 # 1 node Ready
kubectl apply -f k8s/simple/                      # postgres + product on that node
# NodePort 30002 from a browser: allow TCP 30002 from your IP in the cluster security group

# destroy: eks first, then vpc
cd infra/terraform-simple/eks && terraform destroy && cd ../vpc && terraform destroy
```
