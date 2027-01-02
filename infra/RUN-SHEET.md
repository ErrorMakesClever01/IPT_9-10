# Run sheet: the shop goes live

For 30 Dec 2026, start 9:00 AM, goal: live before 1 PM. Paste **one line at a time**. After each block, compare with "Good".

**Starting again after a clean-up (30 Dec, evening, or any later day):** keep the laptop on its charger, because Terraform runs on it. Block 1 (check), block 2 (only `start.ps1`), blocks 3 to 7, then **only 8c**. Skip 2a, 8a and 8b: they were needed once. The shop and the server get new addresses.

**Stop rule:** if a plan wants to destroy anything, or a line says "must be replaced", don't apply it. Ask first.

**Clean-up rule:** AWS raised the CodeBuild limit from 0 to 15 (seen on 30 Dec, about 1:35 AM), and the clean-up job started and ended with `SUCCEEDED`. That is no proof that it cleans up: there was nothing to delete, and the job also says `SUCCEEDED` when the skip switch is on. So this first time, stay until block 9 has finished, and see the 12 AM job as the safety net.

| Block | What | Time | Shop live at about |
|---|---|---|---|
| 1 | Check AWS limits (read-only) | 2 min | |
| 2 | nightly and 3 AM stop, start server and database | 10 min | |
| 3 | Cluster (`eks`) | 15 to 20 min | |
| 4 | Load balancer controller (`addons`) | 3 to 5 min | |
| 5 | Certificate and passwords | 5 min | |
| 6 | product, user, gateway | 5 min | |
| 7 | Load balancer and live checks | 10 min | 10:15 AM if nothing fails |
| 8 | order, separate, only after 7 works | 40 min | |
| 9 | Clean-up | 20 to 25 min | |

Jenkins on the new pipeline comes only after this, if there is time (`jenkins\README.md`).

---

## Block 1: check AWS limits (read-only, free). DONE on 30 Dec

Result: nothing blocks the start. A test load balancer could be created and was deleted again, so AWS allows it. Run it again in the morning only if you want to check your internet address (block 2b).

**Why:** AWS already refused CodeBuild because of a limit. We find the next limit now, not in the middle of the build.

```powershell
cd D:\DevOps\IPT9_10\IPT_9-10\IPT_9-10
powershell -ExecutionPolicy Bypass -File .\infra\scripts\check-before-start.ps1
```

**Good:** `== Result: nothing blocks the start`. If there is a STOP line, solve it first.

The server types that AWS allows on this account's Free plan:

```powershell
aws ec2 describe-instance-types --region ap-south-1 --filters "Name=free-tier-eligible,Values=true" --query "InstanceTypes[].InstanceType" --output text
```

**Good:** `t3.small` is in the list. We use 3 of them. `m7i-flex.large` (one big node) is the other choice, in `infra\terraform\eks\variables.tf`.

---

## Block 2: safety net first, then start the server and database

**2a. nightly. DONE on 30 Dec: skip it on a restart** and go on with "Start the server and database". Why first: the cluster needs a role from this folder, and the safety net should exist before the expensive part.

```powershell
cd D:\DevOps\IPT9_10\IPT_9-10\IPT_9-10\infra\terraform\nightly
terraform plan "-out=tfplan"
```
It asks for `alert_email`: type your email address, not "yes".

**Good:** `7 to add, 2 to change, 0 to destroy`. New: the 3 AM stop, the "never started" email, and a copy of the new `eks` file. Then:

```powershell
terraform apply tfplan
```

Open the email from AWS and click **Confirm subscription**.

**Start the server and database** (their hourly cost starts now; the database needs 5 to 10 minutes, so it starts early):

```powershell
cd D:\DevOps\IPT9_10\IPT_9-10\IPT_9-10
powershell -ExecutionPolicy Bypass -File .\infra\scripts\start.ps1
```

**2b. Only if the check said "my internet address changed".** Why: the server's firewall allows one address only, yours.

```powershell
cd D:\DevOps\IPT9_10\IPT_9-10\IPT_9-10\infra\terraform\base
$ip = "$(Invoke-RestMethod https://checkip.amazonaws.com)".Trim()
$ip
(Get-Content terraform.tfvars) -replace '^admin_cidr.*', "admin_cidr = `"$ip/32`"" | Set-Content terraform.tfvars
Select-String terraform.tfvars -Pattern "^admin_cidr"
terraform plan "-out=tfplan"
```
**Good:** `0 to add, 1 to change, 0 to destroy`, and the change is only `vijay-app-sg`. Then:
```powershell
terraform apply tfplan
```

---

## Block 3: the cluster. uses credits from here: about $0.18 an hour

```powershell
cd D:\DevOps\IPT9_10\IPT_9-10\IPT_9-10\infra\terraform\eks
terraform init
terraform plan "-out=tfplan"
```
**Good:** `13 to add, 0 to change, 0 to destroy`. Then (15 to 20 minutes, keep the window open):
```powershell
terraform apply tfplan
aws eks update-kubeconfig --region ap-south-1 --name strata-eks
kubectl get nodes -o wide
```
**Good:** 3 nodes, `Ready`. (Since 2 January: two for the shop, one for Prometheus and Grafana.)

**If the node group fails** with `not eligible for Free Tier` or `VcpuLimitExceeded`: the cluster itself exists and costs money. Change the switch in `variables.tf` (block 1) and plan again. The plan may say that the failed **node group** must be replaced. That one is fine, because it never worked. Show the plan first.

---

## Block 4: the load balancer controller

**Why:** Kubernetes can't make an AWS load balancer by itself. This program does it.

```powershell
cd D:\DevOps\IPT9_10\IPT_9-10\IPT_9-10\infra\terraform\addons
terraform init
terraform plan "-out=tfplan"
```
**Good:** `5 to add, 0 to change, 0 to destroy`. Then:
```powershell
terraform apply tfplan
kubectl get deployment -n kube-system aws-load-balancer-controller
```
**Good:** `READY 2/2`. Don't go on before that: the controller checks every new gateway pod.

---

## Block 5: certificate and passwords

Do this whole block in **one** window. `$key`, `$srv` and `$p` exist only there. The passwords go from the server into the cluster and are never shown or saved in a file.

```powershell
cd D:\DevOps\IPT9_10\IPT_9-10\IPT_9-10
$key = "D:\DevOps\IPT9_10\ipt-service-server.pem"
$srv = aws ec2 describe-instances --region ap-south-1 --filters "Name=tag:Name,Values=ipt-service-server" "Name=instance-state-name,Values=running" --query "Reservations[0].Instances[0].PublicIpAddress" --output text
$srv
ssh -i $key -o StrictHostKeyChecking=accept-new ubuntu@$srv "cut -d= -f1 ~/strata/.env"
```
**Good:** an address, then only the **names** of the settings, with `USER_DB_PASSWORD`, `PRODUCT_DB_PASSWORD` and `ORDER_DB_PASSWORD`. If ssh times out: block 2b.

```powershell
kubectl apply -f k8s/company/00-namespace.yaml
kubectl create configmap rds-ca -n product --from-file=global-bundle.pem
kubectl create configmap rds-ca -n user --from-file=global-bundle.pem

$p = "$(ssh -i $key ubuntu@$srv "grep '^PRODUCT_DB_PASSWORD=' ~/strata/.env | cut -d= -f2-")".Trim().Trim('"',"'")
$p.Length
kubectl create secret generic product-db -n product --from-literal=DB_USER=product_svc --from-literal=DB_PASSWORD="$p"

$p = "$(ssh -i $key ubuntu@$srv "grep '^USER_DB_PASSWORD=' ~/strata/.env | cut -d= -f2-")".Trim().Trim('"',"'")
$p.Length
kubectl create secret generic user-db -n user --from-literal=DB_USER=user_svc --from-literal=DB_PASSWORD="$p"
Remove-Variable p
```
**Good:** both lengths are more than 0, and every line says `created`.

---

## Block 6: the app

The database address is already in the files. The database must be `available`:

```powershell
aws rds describe-db-instances --region ap-south-1 --db-instance-identifier strata-db --query "DBInstances[0].DBInstanceStatus" --output text
kubectl apply -f k8s/company/10-product.yaml -f k8s/company/20-user.yaml -f k8s/company/30-gateway.yaml
kubectl rollout status deployment/product -n product --timeout=180s
kubectl rollout status deployment/user -n user --timeout=180s
kubectl rollout status deployment/gateway -n gateway --timeout=180s
```
**Good:** three times `successfully rolled out`. That also proves the database answers, because the readiness check of `product` and `user` asks it a question.

**If one hangs:** `kubectl get pods -A`, then `kubectl logs deployment/product -n product --tail=20`.

---

## Block 7: open the shop. uses about $0.03 an hour more

```powershell
kubectl apply -f k8s/company/40-ingress.yaml
kubectl get ingress -n gateway --watch
```
Wait for an ADDRESS (2 to 4 minutes), then press Ctrl+C.

```powershell
$alb = kubectl get ingress strata -n gateway -o jsonpath="{.status.loadBalancer.ingress[0].hostname}"
$alb
curl.exe "http://$alb/health"
curl.exe "http://$alb/api/products"
```
A new address can need 2 to 5 minutes. "Could not resolve host" just means: wait and try again.

**Good:** `/health` says `ok`, and `/api/products` prints the 8 watches. The web page alone is no proof: it shows demo watches when a service is down.

Then in the browser, `http://` and the address:
1. The shop opens and shows the watches.
2. Sign up with a **made-up** email and password. There is no https yet, so nothing is encrypted.
3. Log out and log in again.
4. Open it on a phone with mobile data, to prove it is public.

**No address after 5 minutes:** `kubectl describe ingress strata -n gateway`. The last lines say why. `OperationNotPermitted ... does not support creating load balancers` means AWS must unlock it for the account (support case, "Account and billing", free). Not expected: the test on 30 Dec worked.

**The shop is live.** One last line, so later updates wait for the load balancer:

```powershell
kubectl rollout restart deployment/gateway -n gateway
```

---

## Block 7b: Prometheus and Grafana (after the shop is live)

In CloudShell, in the repository folder: `bash infra/scripts/monitoring.sh install`, then `bash infra/scripts/monitoring.sh open`. What it does and why: [k8s/monitoring/README.md](../k8s/monitoring/README.md).

---

## Block 8: order (only after block 7 works)

**Important:** order `v3` alone is not enough. It asks `product` to reserve stock, and `product:v11` answers "not built yet" (501). So a new `product` image comes first.

**8a. product with the stock routes. DONE on 30 Dec: don't run it again.** It would copy older code over the current product. The existing Jenkins job tests, scans and pushes it.

```powershell
cd D:\DevOps\IPT9_10\IPT_9-10\IPT_9-10
git fetch
git status -sb | Select-Object -First 1
Copy-Item D:\DevOps\IPT9_10\IPT_9-10\order-working\product-change\server.js services\product\src\server.js
Copy-Item D:\DevOps\IPT9_10\IPT_9-10\order-working\product-change\server.test.js services\product\tests\server.test.js
git add services/product/src/server.js services/product/tests/server.test.js
git diff --cached --stat
```
**Good:** the first line shows no "behind", and the last one lists only those 2 files. Then:
```powershell
git commit -m "product: add internal stock routes (from solution/full-app)"
git push
"http://${srv}:8080"
```
Open that address, open the job `ipt-product`, and press **Build Now** if no build started. Then read the new version:

```powershell
$tag = aws ecr describe-images --region ap-south-1 --repository-name strata/product --image-ids imageTag=latest --query "imageDetails[0].imageTags[?@!='latest']|[0]" --output text
$tag
```
**Good:** a version newer than `v11`. Put it into the file, and check before applying:
```powershell
(Get-Content k8s\company\10-product.yaml) -replace 'strata/product:v\d+', "strata/product:$tag" | Set-Content k8s\company\10-product.yaml
Select-String k8s\company\10-product.yaml -Pattern "strata/product:"
kubectl apply -f k8s/company/10-product.yaml
kubectl rollout status deployment/product -n product --timeout=180s
```

**8b. the order image v3. DONE on 30 Dec: don't run it again.** `v3` is in ECR and can't be overwritten. Why on the server: it has Docker, the scanner and permission to push. Why from a Git commit: we can always say which code is in `v3`.

```powershell
git switch -c feature/order-working
Copy-Item D:\DevOps\IPT9_10\IPT_9-10\order-working\services\order\src\* services\order\src\
git add services/order/src
git diff --cached --stat
git commit -m "order: working version taken from solution/full-app, adapted to strata_db"
git push -u origin feature/order-working
git archive --format=tar.gz -o "$env:TEMP\order.tgz" "HEAD:services/order"
git switch feature/vijay-product
scp -i $key "$env:TEMP\order.tgz" ubuntu@${srv}:~/
ssh -i $key ubuntu@$srv
```
**Good:** the stat line lists only files in `services/order/src`. Now you are on the server:
```bash
ECR=$(aws sts get-caller-identity --query Account --output text).dkr.ecr.ap-south-1.amazonaws.com
rm -rf ~/order-build && mkdir ~/order-build && tar xzf ~/order.tgz -C ~/order-build
sudo docker build --pull -t $ECR/strata/order:v3 ~/order-build
sudo trivy image --exit-code 1 --severity HIGH,CRITICAL --ignore-unfixed $ECR/strata/order:v3 && echo "SCAN OK"
```
Push only after `SCAN OK`. A pushed version can never be changed:
```bash
aws ecr get-login-password --region ap-south-1 | sudo docker login --username AWS --password-stdin $ECR
sudo docker push $ECR/strata/order:v3
exit
```

**8c. deploy order** (5 minutes). The only part of block 8 for a restart. Use the same window as block 5 (`$key`, `$srv`) and block 7 (`$alb`). Its login and tables were made on 26 Dec with the other two.
```powershell
kubectl create configmap rds-ca -n order --from-file=global-bundle.pem
$p = "$(ssh -i $key ubuntu@$srv "grep '^ORDER_DB_PASSWORD=' ~/strata/.env | cut -d= -f2-")".Trim().Trim('"',"'")
$p.Length
kubectl create secret generic order-db -n order --from-literal=DB_USER=order_svc --from-literal=DB_PASSWORD="$p"
Remove-Variable p
kubectl apply -f k8s/company/50-order.yaml
kubectl rollout status deployment/order -n order --timeout=180s
curl.exe "http://$alb/api/orders?userId=1"
```
**Good:** `successfully rolled out`, and the last line prints a list (`[]` is fine). Then buy a watch in the browser with your test account and look at "My orders".

**If order fails, the shop stays open:** `kubectl delete -f k8s/company/50-order.yaml`.

---

## Block 9: clean up, before you leave

**Why now and not at 12 AM:** a cluster left on until midnight only uses credits. And you see with your own eyes that the clean-up works.

```powershell
cd D:\DevOps\IPT9_10\IPT_9-10\IPT_9-10
powershell -ExecutionPolicy Bypass -File .\infra\scripts\stop.ps1
```
This first sets the skip switch to "no", because with "skip" the job does nothing and still says `SUCCEEDED`. Then it starts the same job in AWS that runs at 12 AM. It takes about 20 minutes and prints a line every 30 seconds.

**Good:** the last line is `== Done`. The script prints it only when it also sees that the cluster and its load balancer are gone. `SUCCEEDED` alone is not enough. Then check with your own eyes. The first two must print nothing, the last two `stopping` or `stopped`:

```powershell
aws eks list-clusters --region ap-south-1 --query "clusters" --output text
aws elbv2 describe-load-balancers --region ap-south-1 --query "LoadBalancers[].LoadBalancerName" --output text
aws ec2 describe-instances --region ap-south-1 --filters "Name=tag:Name,Values=ipt-service-server" --query "Reservations[].Instances[].State.Name" --output text
aws rds describe-db-instances --region ap-south-1 --db-instance-identifier strata-db --query "DBInstances[0].DBInstanceStatus" --output text
```

**If the job doesn't start, or ends with anything else:** clean up from the laptop. Terraform shows each plan and asks: type `yes`. The last line must be `== Done`.

```powershell
powershell -ExecutionPolicy Bypass -File .\infra\scripts\clean-by-hand.ps1
```

---

## Answers for the institute

| Question | Answer |
|---|---|
| Why two small nodes and not one? | One `t3.small` fits only 11 pods and we have about 18. Two nodes in two zones also keep the shop open if one fails. |
| Why not one large node? | AWS doesn't list `t3.large` for our Free plan, and with one node the shop is down when that node fails. |
| Why 2 copies of each service? | One copy can crash or be updated while the other one serves. |
