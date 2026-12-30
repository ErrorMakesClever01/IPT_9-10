# Files on the EC2 server

Copies of the files created on `ipt-service-server` on 26 Dec 2026.
They do nothing on a laptop. `<RDS_ENDPOINT>` stands for the real database address. No passwords are stored here.

| File here | Where it goes on the server | What it does |
|---|---|---|
| `strata/docker-compose.override.yml` | `~/strata/` | Connects the app to RDS |
| `rds-setup.sh` | `~/` | Creates the logins and tables in RDS (run once) |
| `monitoring/docker-compose.yml` | `~/monitoring/` | Runs Prometheus, Grafana and node-exporter |
| `monitoring/prometheus.yml` | `~/monitoring/` | Lists what Prometheus collects |
| `jenkins/override.conf` | `/etc/systemd/system/jenkins.service.d/` | Sets the Jenkins temp folder |

- **Don't copy `docker-compose.override.yml` to the repo root.** Compose loads it automatically, and local runs would try to use RDS and fail.
- The server also needs the RDS certificate bundle: `~/global-bundle.pem`, copied to `~/strata/rds-ca.pem`.
- The server's `~/strata/docker-compose.yml` is not here. It pulls images from ECR instead of building them.
