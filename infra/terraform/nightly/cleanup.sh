#!/usr/bin/env bash
# Nightly clean-up. Same steps as a careful person would do, in the order that matters:
#   1. Ingress (the controller then deletes the ALB)  2. add-ons  3. cluster  4. stop server  5. stop database
# Safe to run any time: anything already gone or stopped is skipped, not an error.
set -uo pipefail
export AWS_REGION=ap-south-1 AWS_DEFAULT_REGION=ap-south-1
CLUSTER=strata-eks
failed=0

# 0. "Skip tonight" switch (aws ssm put-parameter --name /strata/nightly-skip --value skip --overwrite)
if [ "$(aws ssm get-parameter --name /strata/nightly-skip --query Parameter.Value --output text 2>/dev/null)" = "skip" ]; then
  echo "Skip switch is on: doing nothing tonight, and turning the switch off for tomorrow."
  aws ssm put-parameter --name /strata/nightly-skip --value no --overwrite >/dev/null
  exit 0
fi

if aws eks describe-cluster --name "$CLUSTER" >/dev/null 2>&1; then
  echo "== 1. Delete the Ingress, so the load balancer controller deletes the ALB (before the controller itself goes)"
  aws eks update-kubeconfig --name "$CLUSTER" >/dev/null
  kubectl delete ingress --all -n gateway --ignore-not-found --wait=true --timeout=5m || failed=1

  echo "== 2. Destroy the add-ons (load balancer controller)"
  (cd addons && terraform init -input=false -no-color >/dev/null && terraform destroy -auto-approve -input=false -no-color) || failed=1
else
  echo "== Cluster $CLUSTER not found: nothing to delete inside it"
fi

echo "== 3. Destroy the cluster (no-op if the state is already empty)"
(cd eks && terraform init -input=false -no-color >/dev/null && terraform destroy -auto-approve -input=false -no-color) || failed=1

echo "== Check: no load balancer of this cluster is left (it would keep costing money)"
left=$(aws resourcegroupstaggingapi get-resources --resource-type-filters elasticloadbalancing:loadbalancer \
  --tag-filters Key=elbv2.k8s.aws/cluster,Values="$CLUSTER" --query 'length(ResourceTagMappingList)' --output text)
if [ "${left:-0}" != "0" ]; then echo "WARNING: $left load balancer(s) still exist: delete in EC2 > Load Balancers"; failed=1; fi

echo "== 4. Stop ipt-service-server (only if running)"
state=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].State.Name' --output text)
if [ "$state" = "running" ]; then aws ec2 stop-instances --instance-ids "$INSTANCE_ID" >/dev/null || failed=1; fi
echo "   server was: $state"

echo "== 5. Stop strata-db (only if available). Also undoes AWS's automatic restart after 7 days stopped."
status=$(aws rds describe-db-instances --db-instance-identifier "$DB_ID" --query 'DBInstances[0].DBInstanceStatus' --output text)
if [ "$status" = "available" ]; then aws rds stop-db-instance --db-instance-identifier "$DB_ID" >/dev/null || failed=1; fi
echo "   database was: $status"

[ "$failed" = 0 ] && echo "== Done" || { echo "== Finished with errors (an alert email is sent)"; exit 1; }
