# Checks everything the go-live session needs. It only READS: nothing is created, changed or started, and it costs nothing.
# Run: powershell -ExecutionPolicy Bypass -File .\infra\scripts\check-before-start.ps1
# OK = fine. STOP = solve this first. LOOK = could not be decided here, or only a note.
$region = "ap-south-1"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$key = "D:\DevOps\IPT9_10\ipt-service-server.pem"
$script:stops = 0
function Say($mark, $text) { if ($mark -eq "STOP") { $script:stops++ }; Write-Host ("{0,-5} {1}" -f $mark, $text) }
# Asks AWS and returns the answer as an object, or $null when AWS refuses or has no answer
function Ask { $out = & aws @args --output json 2>$null; if ($LASTEXITCODE -ne 0 -or -not $out) { return $null }; return (($out -join "`n") | ConvertFrom-Json) }

Write-Host "== 1. Laptop"
if (Get-Command terraform -ErrorAction SilentlyContinue) { Say "OK" "terraform is installed" } else { Say "STOP" "terraform is not installed" }
$k = $null
if (Get-Command kubectl -ErrorAction SilentlyContinue) { $k = ((kubectl version --client -o json 2>$null) -join "`n" | ConvertFrom-Json).clientVersion.gitVersion }
if ($k -match '^v1\.(\d+)' -and [int]$Matches[1] -ge 35 -and [int]$Matches[1] -le 37) { Say "OK" "kubectl $k fits a 1.36 cluster" }
elseif ($k) { Say "LOOK" "kubectl $k is more than one version away from the cluster (1.36). Update it: 1.35 to 1.37 is supported" }
else { Say "STOP" "kubectl is not installed" }
if (Test-Path $key) { Say "OK" "server key file found" } else { Say "STOP" "server key not found: $key" }
if (Test-Path (Join-Path $root "global-bundle.pem")) { Say "OK" "database certificate file found" } else { Say "STOP" "global-bundle.pem is not in $root" }

if (-not (Ask sts get-caller-identity)) { Say "STOP" "Can't sign in to AWS from this laptop. The rest can't be checked."; exit 1 }

Write-Host "== 2. Which node may this account start?"
$vars = Get-Content (Join-Path $root "infra\terraform\eks\variables.tf")
$line = $vars | Where-Object { $_ -match '^\s*default\s*=' } | Select-Object -First 1
$type = ""; $count = 0
if ($line -match 'type\s*=\s*"([^"]+)".*count\s*=\s*(\d+)') { $type = $Matches[1]; $count = [int]$Matches[2] }
Write-Host "      Chosen in eks\variables.tf: $count x $type"
$plan = Ask freetier get-account-plan-state --region us-east-1
$free = Ask ec2 describe-instance-types --region $region --filters "Name=free-tier-eligible,Values=true" --query "InstanceTypes[].InstanceType"
if ($plan) {
  Write-Host ("      Account plan: {0}, {1}, credits left: {2} USD, ends: {3}" -f $plan.accountPlanType, $plan.accountPlanStatus, $plan.accountPlanRemainingCredits.amount, $plan.accountPlanExpirationDate)
  if ($plan.accountPlanType -eq "PAID") { Say "OK" "Paid plan: $type is not limited by the Free plan" }
  elseif ($free -contains $type) { Say "OK" "Free plan, and $type is on its list" }
  else { Say "STOP" "Free plan, and $type is NOT on its list. AWS will probably refuse it. Choose another line in eks\variables.tf" }
} else { Say "LOOK" "AWS did not say which plan this account has. Send me this line" }
Write-Host "      Free plan types here: $($free -join ', ')"
$zones = Ask ec2 describe-instance-type-offerings --region $region --location-type availability-zone --filters "Name=instance-type,Values=$type" --query "InstanceTypeOfferings[].Location"
if (($zones -contains "ap-south-1a") -and ($zones -contains "ap-south-1b")) { Say "OK" "$type exists in both zones" } else { Say "STOP" "$type is only in: $($zones -join ', ')" }

$quota = Ask service-quotas get-service-quota --region $region --service-code ec2 --quota-code L-1216C47A --query "Quota.Value"
$cpus = Ask ec2 describe-instances --region $region --filters "Name=instance-state-name,Values=running,pending" --query "Reservations[].Instances[].{cores:CpuOptions.CoreCount,threads:CpuOptions.ThreadsPerCore,name:Tags[?Key=='Name']|[0].Value}"
$used = 0; foreach ($i in @($cpus)) { if ($i -and $i.name -ne "ipt-service-server") { $used += [int]$i.cores * [int]$i.threads } }
$need = 2 + 2 * $count   # every type in our list has 2 vCPU, and so has the Jenkins server
if ($null -eq $quota) { Say "LOOK" "could not read the vCPU limit" }
elseif ($quota -ge $need + $used) { Say "OK" "vCPU limit $quota, other servers use $used, we need $need" }
else { Say "STOP" "vCPU limit $quota, other servers use $used, we need $need. The server or the node will not start" }

Write-Host "== 3. Load balancer"
$albq = Ask service-quotas get-service-quota --region $region --service-code elasticloadbalancing --quota-code L-53DA6B97 --query "Quota.Value"
$albs = Ask elbv2 describe-load-balancers --region $region --query "length(LoadBalancers)"
if ($null -eq $albq) { Say "LOOK" "could not read the load balancer limit" } elseif ($albq -gt $albs) { Say "OK" "load balancer limit $albq, in use $albs" } else { Say "STOP" "load balancer limit $albq, in use $albs" }
$ev = Ask cloudtrail lookup-events --region $region --lookup-attributes "AttributeKey=EventName,AttributeValue=CreateLoadBalancer" --max-items 20 --query "Events[].CloudTrailEvent"
$good = 0; $bad = @(); foreach ($e in @($ev)) { if ($e) { $x = $e | ConvertFrom-Json; if ($x.errorCode) { $bad += $x.errorCode } else { $good++ } } }
if ($good -gt 0) { Say "OK" "this account already made a load balancer in the last 90 days" }
elseif ($bad) { Say "STOP" "AWS refused a load balancer before: $(($bad | Select-Object -Unique) -join ', ')" }
else { Say "LOOK" "nobody made a load balancer here in the last 90 days, so we don't know yet if AWS allows it" }

Write-Host "== 4. What must exist, and what must not"
$images = @{ product = "v11"; user = "v1"; gateway = "9ee0582" }
foreach ($s in $images.Keys) { if (Ask ecr describe-images --region $region --repository-name "strata/$s" --image-ids "imageTag=$($images[$s])" --query "imageDetails[].imagePushedAt") { Say "OK" "image ${s}:$($images[$s])" } else { Say "STOP" "image ${s}:$($images[$s]) not found" } }
if (Ask iam get-role --role-name strata-nightly-cleanup --query "Role.RoleName") { Say "OK" "nightly was applied: its role exists" } else { Say "STOP" "role strata-nightly-cleanup is missing: apply nightly before eks" }
$clusters = Ask eks list-clusters --region $region
if ($null -eq $clusters) { Say "STOP" "could not list the clusters" }
elseif ($clusters.clusters -contains "strata-eks") { Say "LOOK" "cluster strata-eks already exists" }
else {
  Say "OK" "no strata-eks cluster yet"
  foreach ($r in "strata-eks-cluster-role", "strata-eks-node-role", "strata-aws-load-balancer-controller") { if (Ask iam get-role --role-name $r --query "Role.RoleName") { Say "STOP" "old role $r is still there: Terraform can't create it again" } }
}
$v = Ask eks describe-cluster-versions --region $region --query "clusterVersions[].clusterVersion"
if ($v -contains "1.36") { Say "OK" "EKS offers version 1.36" } else { Say "LOOK" "EKS version list: $($v -join ', ')" }

Write-Host "== 5. Server, database, my address"
$srv = Ask ec2 describe-instances --region $region --filters "Name=tag:Name,Values=ipt-service-server" "Name=instance-state-name,Values=running,stopped,stopping,pending" --query "Reservations[].Instances[].State.Name"
Write-Host "      server: $($srv -join ', ')"
$db = Ask rds describe-db-instances --region $region --db-instance-identifier strata-db --query "DBInstances[0].[DBInstanceStatus,Endpoint.Address]"
if ($db) { Write-Host "      database: $($db[0])" } else { Say "STOP" "database strata-db not found" }
if ($db -and $db[1]) {
  foreach ($f in "10-product", "20-user", "50-order") { if (Select-String -Path (Join-Path $root "k8s\company\$f.yaml") -Pattern $db[1] -SimpleMatch -Quiet) { Say "OK" "$f.yaml has the right database address" } else { Say "STOP" "$f.yaml has another database address" } }
}
$ip = ""; try { $ip = "$(Invoke-RestMethod https://checkip.amazonaws.com)".Trim() } catch { }
$rule = Ask ec2 describe-security-groups --region $region --filters "Name=group-name,Values=vijay-app-sg" --query "SecurityGroups[].IpPermissions[?FromPort==``22``][].IpRanges[].CidrIp"
if (-not $ip) { Say "LOOK" "could not read my internet address" } elseif ($rule -contains "$ip/32") { Say "OK" "the firewall allows my address" } else { Say "LOOK" "my internet address changed: do block 2b, or ssh will time out" }

Write-Host "== 6. Clean-up"
$cb = Ask service-quotas get-service-quota --region $region --service-code codebuild --quota-code L-9D07B6EF --query "Quota.Value"
if ($cb -ge 1) { Say "OK" "CodeBuild limit $cb`: the 12 AM job can run" } else { Say "LOOK" "CodeBuild limit is still 0: clean up with clean-by-hand.ps1 before you leave" }
$topic = @(Ask sns list-topics --region $region --query "Topics[].TopicArn") | Where-Object { $_ -like "*:strata-nightly-alerts" }
if ($topic) { $sub = Ask sns list-subscriptions-by-topic --region $region --topic-arn $topic --query "Subscriptions[].SubscriptionArn"; if (@($sub) -like "arn:*") { Say "OK" "alert email is confirmed" } else { Say "LOOK" "alert email is not confirmed: click the link in the email from AWS" } }

Write-Host ""
if ($script:stops -eq 0) { Write-Host "== Result: nothing blocks the start" } else { Write-Host "== Result: $($script:stops) STOP line(s). Solve them before creating the cluster" }
