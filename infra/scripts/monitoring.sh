#!/usr/bin/env bash
# Prometheus and Grafana on strata-eks. Run it in AWS CloudShell, signed in as vijayravi, when the shop is live.
#   bash infra/scripts/monitoring.sh check     reads only: is there room, and what would change?
#   bash infra/scripts/monitoring.sh install   third node, then Prometheus, Grafana and our dashboards. Safe to run again.
#   bash infra/scripts/monitoring.sh open      makes the file that opens Grafana from your computer, and shows the password
set -Eeuo pipefail
export AWS_REGION=ap-south-1 AWS_PAGER="" TF_IN_AUTOMATION=1
unset TF_PLUGIN_CACHE_DIR                        # a shared cache broke the checksum test on 30 December
CLUSTER=strata-eks
W=${WORK_DIR:-/tmp/shop}; mkdir -p "$W/bin"; export PATH=$W/bin:$PATH
export KUBECONFIG=$W/kube-strata                 # own file with only our cluster, so no command can reach kamesh-eks
TF=$(cd "$(dirname "${BASH_SOURCE[0]}")/../terraform" && pwd)
say(){ echo; echo "== $(TZ=Asia/Kolkata date +%H:%M) $*"; }
stop(){ echo; echo "STOP: $*"; trap - ERR; exit 1; }
trap 'say "STOPPED at line $LINENO. Send this text to Claude."' ERR

prepare(){
  local who; who=$(aws sts get-caller-identity --query Arn --output text)
  case "$who" in *:root) stop "you are signed in as root. Sign in as vijayravi.";; esac
  [ "$(aws eks describe-cluster --name $CLUSTER --query cluster.status --output text 2>/dev/null)" = ACTIVE ] || stop "$CLUSTER is not running. Start the shop first."
  rm -f "$KUBECONFIG"; aws eks update-kubeconfig --name $CLUSTER >/dev/null; chmod 600 "$KUBECONFIG"
}

terraform_ready(){
  local a=amd64; [ "$(uname -m)" = aarch64 ] && a=arm64
  [ -x "$W/bin/terraform" ] || { curl -fsSLo "$W/tf.zip" https://releases.hashicorp.com/terraform/1.17.3/terraform_1.17.3_linux_$a.zip; unzip -qo "$W/tf.zip" terraform -d "$W/bin"; }
  local free need=1000; free=$(df -Pm "$W" | awk 'NR==2{print $4}')
  [ -d "$W/tf-eks/providers" ] || need=2000       # the AWS plugin of Terraform is big, and each layer has its own copy
  [ -d "$W/tf-monitoring/providers" ] && need=$((need - 900))
  [ "$free" -ge "$need" ] || stop "only $free MB free in $W, Terraform needs about $need. Send this to Claude."
}

plan(){ # $1 = layer. Makes a saved plan, and puts the list of changes in CHANGES
  cd "$TF/$1"; export TF_DATA_DIR=$W/tf-$1
  terraform init -input=false -no-color >"$W/init-$1.log" 2>&1 || { tail -20 "$W/init-$1.log"; return 1; }
  terraform plan -input=false -no-color -lock-timeout=2m -out="$W/$1.plan" >"$W/plan-$1.log" 2>&1 || { tail -20 "$W/plan-$1.log"; return 1; }
  CHANGES=$(terraform show -json "$W/$1.plan" | jq -r '.resource_changes[]? | select(.change.actions != ["no-op"] and .change.actions != ["read"]) | (.change.actions | join("+")) + " " + .address')
  echo "$1: ${CHANGES:-nothing to change}"
}
# The eks layer also holds the cluster itself. So only one change is allowed: the number of nodes.
plan_node(){ plan eks; [ -z "$CHANGES" ] || [ "$CHANGES" = "update aws_eks_node_group.main" ] || stop "the eks plan wants more than one extra node. Nothing was changed. Send this text to Claude."; }

quota(){ # AWS limits the number of processors (vCPUs) per account and region. A t3.small needs 2.
  local nodes limit used
  nodes=$(kubectl get nodes --no-headers | wc -l)
  [ "$nodes" -lt 3 ] || { echo "Nodes: $nodes. The third one is already there."; return 0; }
  limit=$(aws service-quotas get-service-quota --service-code ec2 --quota-code L-1216C47A --query Quota.Value --output text 2>/dev/null) || { echo "Processor limit: can't be read with this user, so AWS will tell us at the install."; return 0; }
  used=$(aws ec2 describe-instances --filters Name=instance-state-name,Values=pending,running --query 'Reservations[].Instances[].CpuOptions.[CoreCount,ThreadsPerCore]' --output text | awk '{s+=$1*$2} END{print s+0}')
  echo "Processors: $used used of ${limit%.*} allowed. One more node needs 2."
  [ $((used + 2)) -le "${limit%.*}" ] || stop "AWS doesn't allow another node. Nothing was changed. Send this text to Claude."
}

shop_ok(){ local s; for s in gateway product user order; do kubectl -n $s rollout status deployment/$s --timeout="${1:-10s}" >/dev/null || stop "$s is not ready. Repair the shop first."; done; echo "Shop: all four services are ready"; }

case "${1:-}" in
check)
  say "Check only, nothing changes"
  prepare; shop_ok; quota; terraform_ready; plan_node
  echo; echo "GOOD: you can run the install."
  ;;
install)
  say "1/4 Check"
  prepare; shop_ok; quota; terraform_ready; plan_node
  say "2/4 Third node (2 to 4 minutes, the shop keeps running)"
  if [ -n "$CHANGES" ]; then terraform apply -input=false -no-color "$W/eks.plan" | tail -3; fi
  for _ in $(seq 60); do [ "$(kubectl get nodes --no-headers | grep -cw Ready)" -ge 3 ] && break; sleep 5; done
  kubectl get nodes
  [ "$(kubectl get nodes --no-headers | grep -cw Ready)" -ge 3 ] || stop "the third node is not ready after 5 minutes. Send this text to Claude."
  say "3/4 Prometheus, Grafana and our dashboards (3 to 6 minutes)"
  plan monitoring
  if grep -q delete <<<"$CHANGES"; then stop "the plan wants to delete something. Nothing was changed in this step. Send this text to Claude."; fi
  if [ -n "$CHANGES" ]; then terraform apply -input=false -no-color "$W/monitoring.plan" | grep --line-buffered -E 'Creation complete|Modifications complete|Apply complete'; fi
  for _ in $(seq 24); do kubectl -n monitoring get statefulset prometheus-monitoring-prometheus >/dev/null 2>&1 && break; sleep 5; done   # the operator makes it
  kubectl -n monitoring rollout status statefulset/prometheus-monitoring-prometheus --timeout=300s
  kubectl -n monitoring rollout status deployment/monitoring-grafana --timeout=300s
  say "4/4 Does Prometheus reach every service?"
  # The API server passes the question to Prometheus, so nothing has to be opened.
  ask(){ kubectl get --raw "/api/v1/namespaces/monitoring/services/monitoring-prometheus:9090/proxy/api/v1/query?query=$1"; }
  n=0
  for _ in $(seq 24); do n=$(ask probe_success | jq '[.data.result[] | select(.value[1] == "1")] | length' || echo 0); [ "$n" = 5 ] && break; sleep 5; done
  ask probe_success | jq -r '.data.result[] | "  " + .metric.service + ": " + (if .value[1] == "1" then "UP" else "DOWN" end)'
  kubectl get pods -n monitoring
  shop_ok 60s
  [ "$n" = 5 ] || stop "$n of 5 checks are good. Send this text to Claude."
  say "MONITORING IS READY: 5 of 5 checks are good. Next: bash infra/scripts/monitoring.sh open"
  ;;
open)
  prepare
  f=$HOME/grafana-access.yaml
  s=$(aws eks describe-cluster --name $CLUSTER --query cluster.endpoint --output text)
  ca=$(aws eks describe-cluster --name $CLUSTER --query cluster.certificateAuthority.data --output text)
  t=$(kubectl -n monitoring create token monitoring-viewer --duration=8h)   # ends by itself after 8 hours
  rm -f "$f"; (umask 077; cat >"$f" <<Y
apiVersion: v1
kind: Config
clusters: [{ name: strata, cluster: { server: "$s", certificate-authority-data: "$ca" } }]
users: [{ name: monitoring-viewer, user: { token: "$t" } }]
contexts: [{ name: strata, context: { cluster: strata, user: monitoring-viewer, namespace: monitoring } }]
current-context: strata
Y
)
  echo "File for your computer: $f"
  echo "Grafana user:     admin"
  echo "Grafana password: $(kubectl -n monitoring get secret monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 -d)"
  echo "Don't send the password or the file to anybody, and not in a screenshot."
  ;;
*) echo "Use: bash infra/scripts/monitoring.sh check | install | open"; exit 1 ;;
esac
