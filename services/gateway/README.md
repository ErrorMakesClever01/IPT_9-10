# gateway

Owner: Kamesh. nginx serves the website (`public/`) and forwards `/api/users`, `/api/products` and `/api/orders`
to the services (`nginx.conf`). The site works on its own with demo data.

## Student guide: write the Dockerfile (multi-stage, non-root)

Hints, not the answer:
- Use `nginxinc/nginx-unprivileged:1.27-alpine`. It runs as the non-root `nginx` user and listens on **8080**
  (docker-compose.yml maps your laptop's 8088 to it, and `nginx.conf` already says `listen 8080`).
- Stage 1: copy `nginx.conf` to `/etc/nginx/conf.d/default.conf` and `public/` to `/usr/share/nginx/html/`,
  then `RUN nginx -t` so a broken config fails the build.
- Stage 2: same base image, `COPY --from=` stage 1 only the config and the site, `USER nginx`, `EXPOSE 8080`.
- `HEALTHCHECK` with `wget -qO- http://127.0.0.1:8080/health`.

```bash
docker build -t strata-gateway ./services/gateway      # from the repo root
docker run --rm -p 8089:8080 strata-gateway            # http://localhost:8089 (API calls fall back to demo data)
```
Then run everything with `docker compose up -d --build` and open http://localhost:8088.
