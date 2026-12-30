# Stop everything now, in the right order. It starts the SAME AWS job that runs at 12 AM:
# Ingress/ALB -> add-ons -> cluster deleted, then server and database stopped. Run: .\infra\scripts\stop.ps1
$ErrorActionPreference = "Stop"
$region = "ap-south-1"
$byHand = "Run .\infra\scripts\clean-by-hand.ps1 instead."

# skip-tonight.ps1 may have set the switch to "skip". The job would then do nothing and still say SUCCEEDED.
# You are asking for a clean-up now, so switch it back first, and read it again to be sure.
aws ssm put-parameter --region $region --name /strata/nightly-skip --value no --overwrite | Out-Null
$switch = aws ssm get-parameter --region $region --name /strata/nightly-skip --query "Parameter.Value" --output text
if ($LASTEXITCODE -ne 0 -or $switch -ne "no") { Write-Host "Could not set the skip switch to no, so the job was NOT started. $byHand"; exit 1 }

$build = aws codebuild start-build --region $region --project-name strata-nightly-cleanup --query "build.id" --output text
if ($LASTEXITCODE -ne 0 -or -not $build) {
  Write-Host "The AWS job did NOT start, so nothing was cleaned up. $byHand"
  exit 1
}
Write-Host "Clean-up started: $build"
do {
  Start-Sleep -Seconds 30
  $s = aws codebuild batch-get-builds --region $region --ids $build --query "builds[0].buildStatus" --output text
  Write-Host "  $(Get-Date -Format HH:mm:ss)  $s"
} while ($s -eq "IN_PROGRESS")
Write-Host "Finished: $s. Log: CodeBuild > strata-nightly-cleanup in the AWS console."

# Don't trust the word SUCCEEDED alone: look at what is really left in AWS.
$cluster = aws eks list-clusters --region $region --query "contains(clusters, 'strata-eks')" --output text
$lbs = aws resourcegroupstaggingapi get-resources --region $region --resource-type-filters elasticloadbalancing:loadbalancer --tag-filters "Key=elbv2.k8s.aws/cluster,Values=strata-eks" --query "length(ResourceTagMappingList)" --output text
Write-Host "Check: cluster still there: $cluster, load balancers left: $lbs"
if ($s -eq "SUCCEEDED" -and $cluster -eq "False" -and $lbs -eq "0") { Write-Host "== Done" }
else { Write-Host "== NOT finished. Something may still cost money. $byHand"; exit 1 }
