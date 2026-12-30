# jenkins

`Jenkinsfile` is the one pipeline for all four services. Every push: **pull → test → build → scan → push to ECR → (approve) → deploy to that service's namespace → check, or roll back → save the new version in Git**.

## Set up (once, after the cluster exists)

1. **Tools on `ipt-service-server`** (Jenkins already has docker, aws, node and trivy from the product job): install `kubectl` once.
   ```bash
   curl -LO https://dl.k8s.io/release/v1.36.0/bin/linux/amd64/kubectl && sudo install kubectl /usr/local/bin/ && kubectl version --client
   ```
2. **One Pipeline job per service**, named exactly `product`, `user`, `gateway` (later `order`). Each: *Pipeline script from SCM*, Git URL of the repo, branch `*/feature/vijay-product`, Script Path `jenkins/Jenkinsfile`. The job name tells the file which service to build.
3. **Git login for the "Save version in Git" stage: off for now** (`SAVE_VERSION_IN_GIT = false` in the `Jenkinsfile`), because only the repository owner can make this key. Until then, write the live tag into `k8s/company/*-<service>.yaml` by hand after each deploy and push it. Later, when the owner makes the key: on GitHub, make a fine-grained token for this one repository with only *Contents: Read and write*. In Jenkins: Manage Jenkins > Credentials > *Username with password*, ID `github-push`, username = your GitHub name, password = the token. Type it only in Jenkins, never in a file or chat. Then set the switch to `true`. With `true` but no key, the deploy still works, but the build turns yellow and Git keeps the old version.
4. Retire the old `services/product/Jenkinsfile` job after the new `product` job has deployed once.

## Choices, one line each

| Choice | Why |
|---|---|
| One shared file, service from the job name | the same steps for every service; a fix is made once |
| Builds only the service whose folder changed | a change to `user` doesn't rebuild and redeploy `product` |
| `REQUIRE_APPROVAL = true` (top of the file) | a person checks before users see it: safest while learning |
| `REQUIRE_APPROVAL = false` | fully automatic CI/CD, what the institute asked for: every commit that passes all checks goes live, and a failed rollout rolls back by itself |
| Deploys only from `DEPLOY_BRANCH` (`feature/vijay-product`) | teammates' branches can't change the running app; company practice later is `main`, reached through a reviewed pull request |
| Tag `v<build>-<commit>`, never overwritten | you always know which code runs, and roll back to an exact version |
| With `SAVE_VERSION_IN_GIT = true`: after a healthy deploy, Jenkins writes the new tag into `k8s/company/*-<service>.yaml` and pushes it (`save-version.sh`) | Git always names the version that really runs, so a rebuilt cluster starts the same version and not an old one. This commit changes no `services/` folder, so it doesn't deploy again |
| `order` not in `ENABLED` yet | its code isn't on the branch; add it to the list when it is |

## Permissions (no keys stored in Jenkins)

- **AWS:** the server's role `jenkins-ecr-role`, policy `strata-ci` (in `infra/terraform/base`): push only to the four `strata/*` repositories, and find the cluster.
- **Kubernetes:** an access entry (in `infra/terraform/eks`) with edit rights **only** in `gateway`, `product`, `user`, `order`. Nothing cluster-wide.

## Outside the pipeline, on purpose

- **Terraform:** run by hand with a reviewed plan. A wrong pipeline step could delete AWS resources; a person reads every plan first.
- **Database Secrets** (`product-db`, `user-db`, `order-db`): created once by hand. Passwords never go into Git or Jenkins logs.
- **First deploy of the YAML** (`kubectl apply -f k8s/company`): by hand, with the steps in `k8s/company/README.md`. Jenkins then only changes the image version in the cluster (and in Git, once `SAVE_VERSION_IN_GIT` is `true`). **Run `git pull` before you apply the YAML again**, so your laptop has the newest version.

## Can a t3.small (2 GB, 20 GB disk) do this?

Yes, **one build at a time**. Limits to set:
- Manage Jenkins > Nodes > Built-In Node > **Number of executors: 1** (two Docker builds at once run out of memory).
- A **2 GB swap file** on the server (stops the out-of-memory killer during `npm ci` + Trivy):
  `sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile && echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab`
- The pipeline removes its image after each build and keeps 15 builds. Check disk with `df -h /`; if it passes 80 %, set `server.disk_gb = 30` in `infra/terraform/base`.
