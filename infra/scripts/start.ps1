# Start the always-kept parts: ipt-service-server (Jenkins) and strata-db. Run from PowerShell: .\infra\scripts\start.ps1
# The cluster is NOT started here: create it with Terraform when you need it (infra\terraform\README.md, step "Daily").
$ErrorActionPreference = "Stop"
$region = "ap-south-1"

$id = aws ec2 describe-instances --region $region --filters "Name=tag:Name,Values=ipt-service-server" "Name=instance-state-name,Values=stopped,running" --query "Reservations[0].Instances[0].InstanceId" --output text
aws ec2 start-instances --region $region --instance-ids $id | Out-Null
Write-Host "Starting server $id"

$db = aws rds describe-db-instances --region $region --db-instance-identifier strata-db --query "DBInstances[0].DBInstanceStatus" --output text
if ($db -eq "stopped") { aws rds start-db-instance --region $region --db-instance-identifier strata-db | Out-Null; Write-Host "Starting strata-db (about 5-10 minutes)" }
else { Write-Host "strata-db is already: $db" }

aws ec2 wait instance-running --region $region --instance-ids $id
$ip = aws ec2 describe-instances --region $region --instance-ids $id --query "Reservations[0].Instances[0].PublicIpAddress" --output text
Write-Host "Server is running. New public IP: $ip  (Jenkins: http://${ip}:8080)"
