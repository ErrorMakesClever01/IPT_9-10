# k8s/basic: Pod + Service files (learning version)

Plain, fully commented files: one **Pod** and one **Service** per STRATA service, in their own namespace
`strata-basic`. They show the building blocks one by one. The production-style version with Deployments,
HPAs, Ingress and NetworkPolicies is in `k8s/base` (namespace `strata`); the two never mix.

| File | Objects | Port | Service type |
|---|---|---|---|
| `00-namespace.yaml` | Namespace `strata-basic` | | |
| `01-db-secret.yaml` | Secret `db-logins` (placeholder DB logins) | | |
| `db.yaml` | Pod + Service `db` (practice Postgres 16, data not kept) | 5432 | ClusterIP |
| `user.yaml` | Pod + Service `user` | 3001 | ClusterIP |
| `product.yaml` | Pod + Service `product` (+ `/metrics` annotations) | 3002 | ClusterIP |
| `order.yaml` | Pod + Service `order` (+ `USER_SERVICE_URL`, `PRODUCT_SERVICE_URL`) | 3003 | ClusterIP |
| `gateway.yaml` | ConfigMap (nginx config) + Pod + Service `gateway` | 8080 (Service 80, node 30088) | NodePort |

## Pod, Deployment, Service: what each one is

- **Pod**: the smallest thing Kubernetes runs. One or more containers that share an IP address. A bare Pod
  is not replaced if it dies, its node fails or you delete it. Its IP changes every time it is recreated.
- **Deployment**: keeps N copies of a Pod template running, replaces failed Pods and does rolling updates
  (`kubectl set image`). It creates a ReplicaSet, which creates the Pods. Use this for real apps (`k8s/base`).
- **Service**: a stable name and IP in front of Pods. It finds its Pods by **labels**, not by name, so it keeps
  working when Pods are replaced. The list of Pod IPs it currently sends to is the **Endpoints** object.

## How a Service finds its Pods (labels and selectors)

```yaml
# Pod                                # Service
metadata:                            spec:
  labels:                              selector:
    app: product   <---- matches ---->   app: product
```

If the labels don't match, the Service has no endpoints and calls fail with "connection refused".
Check with `kubectl -n strata-basic get endpoints product`.

## The ports

| Field | Where | Meaning |
|---|---|---|
| `containerPort` | Pod | the port the app listens on (3002); a label, it doesn't open anything |
| `port` | Service | the port callers use: `http://product:3002` |
| `targetPort` | Service | which Pod port to forward to; here the port **name** `http` |
| `nodePort` | Service (NodePort only) | port opened on every node, 30000-32767 (gateway: 30088) |

## Service types

| Type | Reachable from | Used here for |
|---|---|---|
| ClusterIP (default) | inside the cluster only | user, product, order, db |
| NodePort | `<node-ip>:<nodePort>` from outside | gateway on a local cluster |
| LoadBalancer | a cloud load balancer | (on EKS we use an Ingress + ALB instead) |
| ExternalName | DNS alias to an outside name | `db` -> RDS in `k8s/base` |

## Try it on a local cluster (kind, minikube or Docker Desktop)

```bash
# 1. build the images and make them visible to the cluster (kind example)
docker build -t strata/product:latest services/product        # same for user, order, gateway
kind load docker-image strata/product:latest                   # minikube: minikube image load ...

# 2. create everything (files are applied in name order: namespace and secret first)
kubectl apply -f k8s/basic/

# 3. once: create the service logins and schemas in the practice Postgres
kubectl -n strata-basic exec -it db -- psql -U postgres -d strata_db
#   CREATE ROLE product_svc LOGIN PASSWORD 'change-me-product';
#   CREATE SCHEMA product_svc AUTHORIZATION product_svc;
#   ALTER ROLE product_svc SET search_path = product_svc;
#   (same for user_svc and order_svc, passwords as in 01-db-secret.yaml)

# 4. look at it
kubectl -n strata-basic get pods -o wide                       # STATUS Running, READY 1/1, each Pod's IP
kubectl -n strata-basic get svc,endpoints                      # Service IPs and the Pod IPs behind them
kubectl -n strata-basic describe pod product                   # events: image pull, probes, restarts
kubectl -n strata-basic logs product                           # "product service listening on 3002"
kubectl -n strata-basic port-forward svc/gateway 8088:80       # site on http://localhost:8088
kubectl -n strata-basic run curl --rm -it --image=curlimages/curl -- curl -s http://product:3002/health

# 5. see why a Deployment matters
kubectl -n strata-basic delete pod product                     # it is gone for good: nothing recreates it
kubectl -n strata-basic get endpoints product                  # empty: the Service has nowhere to send traffic
kubectl apply -f k8s/basic/product.yaml                        # bring it back by hand

# 6. clean up
kubectl delete namespace strata-basic                          # deletes everything inside it
```
