# k8s/simple: product service on EKS

- `1-secret.yaml`: DB login
- `2-postgres.yaml`: Postgres + Service `db` with the 8 watches (product needs it: `/health` checks the DB)
- `3-product-deployment.yaml`: product Deployment
- `4-product-service.yaml`: product NodePort Service

Replace `<ACCOUNT_ID>` in `3-product-deployment.yaml` (`aws sts get-caller-identity --query Account --output text`).

```bash
kubectl apply -f k8s/simple/
kubectl get pods,svc
kubectl port-forward svc/product 3002:3002     # http://localhost:3002/api/products
kubectl delete -f k8s/simple/
```

Or open `http://<node-public-ip>:30002/api/products` after allowing TCP 30002 from your IP in the node's security group.
