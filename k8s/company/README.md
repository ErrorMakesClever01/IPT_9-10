# STRATA on EKS, the way a company runs it

Files:
- `infra/terraform`: all AWS parts as code (network, database, server, ECR, cluster, add-ons, 12 AM clean-up). Start with its README.
- `k8s/company`: the app
- `jenkins/Jenkinsfile`: one CI/CD pipeline for all services (see `jenkins/README.md`)

```
Internet
  -> ALB  (AWS DNS name, port 80; made from 40-ingress.yaml by the AWS Load Balancer Controller)
  -> gateway x2   (namespace gateway: Ingress + ClusterIP Service)
       -> product x2  product.product.svc.cluster.local:3002 (namespace product) --\
       -> user x2     user.user.svc.cluster.local:3001       (namespace user)    ----> RDS strata-db (private, verified SSL)
```

## Why one namespace per service (to say to the institute)

"Each service is owned and deployed separately, so each one gets its own namespace. That's its own room, with its own passwords and its own permissions. The product pipeline can only deploy product, a developer can only see their own service, and a mistake in one namespace can't break the others. The price is a little repetition: the RDS certificate and the database login are created in every namespace that needs them. Services call each other by full name, like `product.product.svc.cluster.local`."

## Each choice, why, and the shortcut it replaces

| Choice | Why (to say to the institute) | Replaces |
|---|---|---|
| **Ingress + one ALB** (AWS Load Balancer Controller) | One public entry, managed by AWS, that can route many services and paths and add HTTPS later. Everything behind it stays private. | NodePort + security-group hole; tunnel; LoadBalancer Service per app |
| **All services ClusterIP, called by DNS name** | Pods change IP on every restart; the name `service.namespace.svc.cluster.local` never changes, and nothing inside is reachable from outside. | Calling by node IP and port |
| **Target type `ip`** | The ALB sends traffic straight to the pods, so no node port is used at all. | NodePort behind the load balancer |
| **One namespace per service** (`gateway`, `product`, `user`, `order`) | Each service has its own passwords, permissions and limits. The product pipeline can't touch user, and a mistake in one service stays there. Trade-off: shared things (the RDS certificate) are copied into each namespace, and calls between services use the long name `service.namespace.svc.cluster.local`. | Everything in `default` |
| **Access by role** | Developers get view-only on their own service's namespace, which can't read Secrets. Only the pipeline and admins deploy and see passwords. | Everyone with edit rights |
| **2 replicas, spread over 2 nodes in 2 zones** | One copy can crash, or a node can be replaced, and the shop stays open. | 1 replica on 1 node |
| **Readiness + liveness probes** | Readiness: send traffic only to pods that can reach the database. Liveness: restart a pod only if it is truly stuck, not because the database is slow. | No checks |
| **Requests and limits** | The scheduler knows how much room each pod needs, and one bad pod can't eat the whole node's memory. | Unlimited pods |
| **Rolling update, maxUnavailable 0 + PodDisruptionBudget** | New versions go out one pod at a time with no downtime; `kubectl rollout undo` goes back in seconds. | Delete and recreate |
| **Fixed image versions** (`v11`, `v1`, `9ee0582`) | You always know exactly what runs, and rollback means going back to a known version. | `latest` |
| **Infrastructure as code in two layers** (cluster, then add-ons) | Cluster and add-ons have separate lifecycles; destroy goes in reverse order so nothing is left behind. | Clicking in the console; one big folder |
| **Pod Identity for AWS permissions** | The controller gets a role only it can use, with no access keys stored anywhere. | Keys in files, or giving the node every permission |

## Cost
3 x t3.small (the shop's 18 pods need two nodes, monitoring needs the third; 11 pods fit on one) + EKS + ALB = **about $0.22/hour (₹20)**, plus the server and database. Delete everything the same day (Cleanup below).

## Go live

All commands, in order, with what you should see: [infra/RUN-SHEET.md](../../infra/RUN-SHEET.md). Before every **later** rebuild, run `git pull` first, so you have the versions Jenkins saved.

## CI/CD with Jenkins (after the ALB works)

```
git push -> Jenkins (polls every 2 min) -> test -> build -> scan -> push product:v<build> to ECR -> approve -> deploy -> healthy? else roll back
```

**How the push starts the build**
- **Now: polling** (`pollSCM('H/2 * * * *')` in the Jenkinsfile). Jenkins asks GitHub every 2 minutes if there is a new commit. It works now because Jenkins calls out; GitHub never has to reach port 8080, which is open only to your IP.
- **Company way: a webhook.** GitHub calls Jenkins the moment you push. That needs Jenkins reachable from GitHub over HTTPS, usually behind a load balancer with a domain and certificate, and allowing only GitHub's webhook IP ranges (`https://api.github.com/meta`, `hooks`). That is a "later" step, with the domain.

**CI/CD steps (after the shop is live)**

```powershell
# 8. Install kubectl on the Jenkins server (one time; same minor version as the cluster)
ssh -i D:\DevOps\IPT9_10\ipt-service-server.pem ubuntu@$srv   # $srv: see block 5 of the run sheet
```
```bash
# on the server:
V=$(curl -Ls https://dl.k8s.io/release/stable-1.36.txt)          # latest 1.36.x
curl -LO "https://dl.k8s.io/release/$V/bin/linux/amd64/kubectl"
sudo install -m 0755 kubectl /usr/local/bin/kubectl && rm kubectl
kubectl version --client                                         # should print v1.36.x
# check Jenkins' role can reach the cluster (terraform added the access in step 1):
sudo -u jenkins aws eks update-kubeconfig --region ap-south-1 --name strata-eks --kubeconfig /tmp/kc
sudo -u jenkins kubectl --kubeconfig /tmp/kc auth can-i patch deployments -n product  # yes
sudo -u jenkins kubectl --kubeconfig /tmp/kc auth can-i patch deployments -n user     # yes (all four app namespaces)
sudo -u jenkins kubectl --kubeconfig /tmp/kc auth can-i get nodes                     # no (good: nothing cluster-wide)
rm /tmp/kc; exit
```

9. Put the pipeline in Git: commit the `jenkins` and `k8s/company` folders on `feature/vijay-product` and push (`k8s/company` too, because Jenkins saves each new version there, and an uncommitted local change would block `git pull`), then create the jobs as in `jenkins/README.md`. In a company this goes through a pull request.
10. In Jenkins, open job `product` and click **Build Now** once. Jenkins reads the new file and registers the 2-minute polling; from then on every push starts it by itself.
11. Make a small visible change in product (for example a log message), commit and push. Within 2 minutes the build starts. At **Approve**, click **Deploy**.
12. Watch: `kubectl get pods -n product -w`. New pods come up one at a time, the old ones leave, and the site stays up. `kubectl rollout history deployment/product -n product` shows "Jenkins build N".

**user and gateway follow the same pattern** (after product works):
- The `user` and `gateway` jobs use the same `jenkins/Jenkinsfile`; Jenkins may already deploy to all four namespaces (`infra/terraform/eks/jenkins.tf`).
- She changes her service only by pull request. CODEOWNERS sends it to her for review, and the pipeline deploys after merge and approval. She never needs edit access to the cluster.
- The gateway gets its own job the same way; its image tag can stay the Git commit (`9ee0582`-style).

## Order

Block 8 in [infra/RUN-SHEET.md](../../infra/RUN-SHEET.md). `product` needs the stock routes first (newer than v11), then `order:v3`. Until then the site works, and only `/api/orders` falls back to demo orders.

## Show the company features (5 minutes, free)

```powershell
kubectl delete pod -n product -l app=product --wait=false   # "kill" product pods: they come back, the site stays up
kubectl get pods -n product -w                             # watch them come back (Ctrl+C)

kubectl set image deployment/product -n product product=414904928550.dkr.ecr.ap-south-1.amazonaws.com/strata/product:v10   # rolling update
kubectl rollout status deployment/product -n product
kubectl rollout history deployment/product -n product
kubectl rollout undo deployment/product -n product         # rollback to v11
```

The `set image` above is only to demonstrate. In a company the version changes in Git, through the pipeline.

## Bhuvaneshwari: view only (the company way)

```powershell
$arn = "arn:aws:iam::414904928550:user/Bhuvaneshwari"
aws eks create-access-entry --cluster-name strata-eks --region ap-south-1 --principal-arn $arn
aws eks associate-access-policy --cluster-name strata-eks --region ap-south-1 --principal-arn $arn --policy-arn arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy --access-scope "type=namespace,namespaces=user"
```

- She can see pods and logs in `user`, but can't change anything or read Secrets.
- Why still view-only, now that `user` is hers alone: in a company nobody deploys to production by hand, not even the owner. Changes go through review and the pipeline, so every deploy is tested and recorded. (Edit rights in a test namespace would be fine.)
- She changes her service with a pull request to Git, and the pipeline deploys it.
- Who can read the passwords: only the cluster admin (you) and, later, the pipeline.

## Cleanup, always in this order

`.\infra\scripts\stop.ps1` does all of this in AWS (the same job that runs at 12 AM). By hand:

```powershell
kubectl delete -f k8s/company/40-ingress.yaml        # 1. the ALB goes first (the controller deletes it)
aws elbv2 describe-load-balancers --region ap-south-1 --query "LoadBalancers[].LoadBalancerName" --output text   # 2. wait until EMPTY
cd infra\terraform\addons
terraform destroy                                    # 3. the controller (5 to destroy)
cd ..\eks
terraform destroy                                    # 4. the cluster (13 to destroy)
aws eks list-clusters --region ap-south-1            # 5. empty
```

- If you destroy the controller or the cluster before step 1, nobody is left to delete the ALB.
- It then stays in your VPC and keeps costing money. You'd have to delete it by hand: EC2 > Load Balancers, plus its target groups and its security group.
