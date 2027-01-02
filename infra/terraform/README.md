# infra/terraform

Everything in AWS that STRATA uses, written as code. Each folder is a **layer** with its own state, so a mistake in one plan can't touch another.

| Folder | What it controls | Lifetime | Why it is separate |
|---|---|---|---|
| `bootstrap` | the S3 bucket that holds the state of every layer | permanent, run **once** | must exist before all the others |
| `base` | `vijay-vpc`, 4 subnets, internet gateway, route table, `vijay-app-sg`, `vijay-db-sg`, `strata-db`, `ipt-service-server`, `jenkins-ecr-role` | permanent (server and database only **stopped**) | holds your data and Jenkins: changed rarely, never destroyed |
| `ecr` | `strata/product`, `user`, `gateway`, `order` | permanent | images must survive when the cluster goes |
| `nightly` | 12 AM clean-up job, timer, failure email | permanent | runs inside AWS when your laptop is off |
| `eks` | `strata-eks` cluster, 3 × t3.small nodes (switch: `eks\variables.tf`), Jenkins access | **daily** (create, then destroy) | the main cost: about $0.18/h |
| `addons` | AWS Load Balancer Controller | **daily** | needs the cluster; must go before it |
| `monitoring` | Prometheus and Grafana, one dashboard per service (see [k8s/monitoring](../../k8s/monitoring/README.md)) | **daily** | if it fails, the shop is not touched; it goes away with the cluster |

The layers read each other's **outputs** (`terraform_remote_state`), not AWS names. `eks` has no link to `ecr`: destroying the cluster never touches images.
`bootstrap`, `base`, `ecr` and the database/server have `prevent_destroy`; RDS also has deletion protection.

## Stop rule (every plan, every day)

Read the plan line `Plan: X to import, Y to add, Z to change, N to destroy`.
**If N is not 0, or any line says `must be replaced`, stop and don't apply.** Ask first.
Expected "change" lines are tags, and the three intended fixes in `base`.

**Going live:** follow [RUN-SHEET.md](../RUN-SHEET.md), block by block.

## First run, in this order (steps 1 to 3b done on 30 Dec)

**1. State bucket (once), folder `bootstrap`.** Why: state in S3 is kept safe, versioned and locked, and the 12 AM job needs it. Terraform makes the bucket too, so its settings are code. The bucket can't hold its own record before it exists, so the first record is kept on the laptop and then moved.
```powershell
cd infra\terraform\bootstrap
terraform init
terraform plan                                  # must say: 4 to add, 0 to change, 0 to destroy
terraform apply                                 # type yes
Rename-Item backend.tf.later backend.tf         # now tell Terraform to use the new bucket
terraform init -migrate-state                   # type yes: moves the record from the laptop into the bucket
terraform plan                                  # must say: No changes
```

**2. Values for `base` (read-only commands).** Copy `base\terraform.tfvars.example` to `base\terraform.tfvars` and fill it from these:
```powershell
aws ec2 describe-vpcs --region ap-south-1 --filters "Name=tag:Name,Values=vijay-vpc" --query "Vpcs[].[VpcId,CidrBlock]" --output table
aws ec2 describe-subnets --region ap-south-1 --filters "Name=tag:Name,Values=vijay-*" --query "Subnets[].[Tags[?Key=='Name']|[0].Value,SubnetId,CidrBlock,AvailabilityZone,MapPublicIpOnLaunch]" --output table
aws ec2 describe-internet-gateways --region ap-south-1 --filters "Name=tag:Name,Values=vijay-igw" --query "InternetGateways[].InternetGatewayId" --output text
aws ec2 describe-route-tables --region ap-south-1 --filters "Name=tag:Name,Values=vijay-public-rt" --query "RouteTables[].RouteTableId" --output text
aws ec2 describe-security-groups --region ap-south-1 --filters "Name=group-name,Values=vijay-app-sg,vijay-db-sg" --query "SecurityGroups[].[GroupName,GroupId,Description]" --output table
aws ec2 describe-instances --region ap-south-1 --filters "Name=tag:Name,Values=ipt-service-server" --query "Reservations[].Instances[].[InstanceId,ImageId,KeyName,InstanceType,IamInstanceProfile.Arn]" --output table
aws rds describe-db-instances --region ap-south-1 --db-instance-identifier strata-db --query "DBInstances[0].[MasterUsername,DBName,EngineVersion,DBInstanceClass,AllocatedStorage,StorageEncrypted,DBSubnetGroup.DBSubnetGroupName]" --output table
aws iam list-attached-role-policies --role-name jenkins-ecr-role --output table
(Invoke-RestMethod https://checkip.amazonaws.com).Trim()   # your IP for admin_cidr (add /32)
```
If a subnet range, zone, security-group description, DB user name or key name differs from `base\variables.tf`, put the AWS value in `terraform.tfvars`. These can't change in place, so a wrong value shows as "must be replaced" (the stop rule catches it).
`StorageEncrypted` is `True` in AWS, so `database.tf` has `storage_encrypted = true`. Never remove it: Terraform would want to rebuild the database.

Your IP changes often. Before each `base` plan, run this inside `infra\terraform\base`:
```powershell
$ip = "$(Invoke-RestMethod https://checkip.amazonaws.com)".Trim()
$ip                                             # must show an address like 49.x.x.x; if empty, stop here
(Get-Content terraform.tfvars) -replace '^admin_cidr.*', "admin_cidr = `"$ip/32`"" | Set-Content terraform.tfvars
Select-String terraform.tfvars -Pattern "^admin_cidr"   # must show your address, not "/32" alone
```

**3. Apply in order.** Each folder: `terraform init`, `terraform plan`, read it, `terraform apply`.

| Order | Folder | The plan should show |
|---|---|---|
| a | `ecr` | first `terraform init -migrate-state`, run **alone** (answer yes: moves today's local state to S3). Then `terraform state list` must still show the product repository. Plan: **3 to import** (user, gateway, order), **4 to add** (lifecycle policies), product **moved** with an in-place change (tag rule, tags), **0 to destroy** |
| b | `base` | **all to import**, 0 to add except the new `strata-ci` policy; changes: `publicly_accessible` false, port 22 removed from `vijay-db-sg`, 5432 from the public subnets added, ELB tags on public subnets, IMDSv2, tags. **0 to destroy** |
| c | `nightly` | `terraform apply -var alert_email=you@example.com` (your address, typed here only). 27 new resources in total. Confirm the email AWS sends you. **Before `eks`, test it with `stop.ps1`: the job must really start** |
| d | `eks` | 13 to add (about 15 minutes) |
| e | `addons` | 5 to add |

**`base` needs `strata-db` running** (AWS refuses to change a stopped database), and always a saved plan, so exactly what you reviewed is applied:
```powershell
terraform plan "-out=base.tfplan"      # read it: 0 to destroy, no "must be replaced"
terraform apply base.tfplan            # does only what that plan showed
```

Then the app (`k8s\company\README.md`), then Jenkins (`jenkins\README.md`), then order.

## Daily, after tomorrow

- **Start:** `.\infra\scripts\start.ps1` (server + database), then `eks` and `addons` apply, then the app.
- **Stop:** `.\infra\scripts\stop.ps1` (same AWS job as 12 AM: Ingress/ALB, add-ons, cluster deleted; server and database stopped).
- **Forgot?** At 12:00 AM India time the job runs by itself. Already gone or stopped = skipped, no error. It also re-stops `strata-db` when AWS restarts it after 7 days.
- **Working late:** `.\infra\scripts\skip-tonight.ps1` skips only the next run.
- **The AWS job can't start** (`Cannot have more than 0 builds in queue`: the CodeBuild limit was 0 until 30 Dec): run `.\infra\scripts\clean-by-hand.ps1`. It does the same steps from the laptop. Never leave a cluster running unattended before the job has deleted a real one once.
- **3 AM safety net** (`nightly\backstop.tf`): stops only the server and the database, without CodeBuild. `skip-tonight.ps1` doesn't skip it.
- **Failure:** you get an email, also when the job never started; the log is in CodeBuild > `strata-nightly-cleanup`.

**Test the clean-up once (while you watch):** after `eks` and `addons` are up, run `stop.ps1`. Check in the console that the load balancer, cluster and nodes are gone and the server and database are stopped. Then `terraform plan` in `eks` should show 13 to add: the state knows the cluster is gone.

**Cost of the clean-up:** Scheduler, SNS email and the SSM switch are free at this size. CodeBuild small Linux: about 1-2 minutes when nothing is running, about 20 minutes when it deletes a cluster; 100 minutes a month are free, after that about $0.005 a minute. So about $0 to $3 a month, compared with about $4 for one forgotten night of the cluster.

## The account is on the AWS Free plan (checked 30 Dec)

- **It ends** after six months, or earlier when the credits are used up. The project's date is **11 March 2027**; check it with:
  `aws freetier get-account-plan-state --region us-east-1`
- **What AWS does then:** it suspends the account and you lose access. It keeps the data for 90 days. If nobody upgrades to the Paid plan in that time, AWS erases everything for good.
- **So before that date, keep a copy outside AWS:** code in Git (push it), a `pg_dump` of `strata-db`, the images (`docker save`), the Jenkins jobs, and the state bucket.
- **Server types:** AWS lists only some types for this plan (`t3.small` and `m7i-flex.large` are on it, `t3.large` is not).
- **CodeBuild:** the limit was 0 and is 15 since 30 Dec, so the 12 AM job can start. `clean-by-hand.ps1` stays as the second way.

## Never

- `terraform destroy` in `bootstrap`, `base` or `ecr` (it refuses anyway, because of `prevent_destroy`).
- Anything outside these names: the account is shared (`strata-vpc` and teammates' users are not ours).

## Later steps

- **Database password in Secrets Manager:** set `manage_master_user_password` on the existing database (remove it from `ignore_changes`), then update the admin password in `deploy/ec2` scripts. Why: nobody keeps the admin password in files.
- **Jenkins disk:** set `server.disk_gb = 30` in `base` (in-place, about $1 a month more) if builds fill the 20 GB.
- **Remove broad Jenkins policies:** after the pipeline works with `strata-ci`, detach the older managed policies of `jenkins-ecr-role`.
