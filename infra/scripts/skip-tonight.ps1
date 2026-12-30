# Working late? The next 12 AM clean-up does nothing (only that one night), then switches itself back on.
aws ssm put-parameter --region ap-south-1 --name /strata/nightly-skip --value skip --overwrite | Out-Null
Write-Host "Tonight's clean-up will be skipped. Remember to run .\infra\scripts\stop.ps1 when you finish."
