# Clean up from the laptop, without the AWS job. Use it when stop.ps1 or the 12 AM job can't run.
# Same order as the job: Ingress/load balancer -> add-ons -> cluster -> stop server and database.
# Terraform shows each plan and asks before it deletes: read it, then type yes. It never touches base or ecr.
$region = "ap-south-1"
$tf = Join-Path $PSScriptRoot "..\terraform"
$ok = $true

$found = aws eks list-clusters --region $region --query "contains(clusters, 'strata-eks')" --output text
if ($LASTEXITCODE -ne 0) { Write-Host "Can't reach AWS. Nothing was changed."; exit 1 }

if ($found -eq "True") {
  Write-Host "== 1. Delete the Ingress and wait: the controller then deletes the load balancer"
  aws eks update-kubeconfig --region $region --name strata-eks | Out-Null
  kubectl delete ingress --all -n gateway --ignore-not-found --wait=true --timeout=5m
  if ($LASTEXITCODE -ne 0) { $ok = $false }

  $left = aws resourcegroupstaggingapi get-resources --region $region --resource-type-filters elasticloadbalancing:loadbalancer --tag-filters "Key=elbv2.k8s.aws/cluster,Values=strata-eks" --query "length(ResourceTagMappingList)" --output text
  if ($left -ne "0") { Write-Host "A load balancer still exists (or could not be checked). Keeping the controller, so it can finish."; $ok = $false }

  if ($ok) {
    Write-Host "== 2. Destroy the add-ons. Expect: 5 to destroy"
    terraform "-chdir=$tf\addons" init -input=false | Out-Null
    terraform "-chdir=$tf\addons" destroy
    if ($LASTEXITCODE -ne 0) { $ok = $false }
  }
} else { Write-Host "== Cluster strata-eks not found: nothing to delete inside it" }

if ($ok) {
  Write-Host "== 3. Destroy the cluster. Expect: 13 to destroy (0 if it is already gone). About 15 minutes"
  terraform "-chdir=$tf\eks" init -input=false | Out-Null
  terraform "-chdir=$tf\eks" destroy
  if ($LASTEXITCODE -ne 0) { $ok = $false }
}

Write-Host "== 4. Stop the server and the database (only if they are running)"
$id = aws ec2 describe-instances --region $region --filters "Name=tag:Name,Values=ipt-service-server" "Name=instance-state-name,Values=running" --query "Reservations[].Instances[].InstanceId" --output text
if ($id) { aws ec2 stop-instances --region $region --instance-ids $id | Out-Null; Write-Host "   server: stopping" } else { Write-Host "   server: not running" }
$db = aws rds describe-db-instances --region $region --db-instance-identifier strata-db --query "DBInstances[0].DBInstanceStatus" --output text
if ($db -eq "available") { aws rds stop-db-instance --region $region --db-instance-identifier strata-db | Out-Null; Write-Host "   database: stopping" } else { Write-Host "   database: $db" }

Write-Host "== 5. Check: what is left in AWS"
$left = aws eks list-clusters --region $region --query "contains(clusters, 'strata-eks')" --output text
Write-Host "   cluster still there: $left"
if ($ok -and $left -eq "False") { Write-Host "== Done" }
else { Write-Host "== NOT finished. The cluster may still cost money. Read the messages above, then run this script again."; exit 1 }
