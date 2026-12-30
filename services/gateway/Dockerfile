# ---- Stage 1: put the config and the site in place, and check the config ----
FROM nginxinc/nginx-unprivileged:1.30.6-alpine3.24 AS build
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY public/ /usr/share/nginx/html/
# A broken nginx.conf fails the build here instead of at runtime.
RUN nginx -t

# ---- Stage 2: runtime, non-root nginx listening on 8080 ----
FROM nginxinc/nginx-unprivileged:1.30.6-alpine3.24
# Install the newest Alpine security fixes. Only this step needs root; USER nginx below switches back.
USER root
RUN apk upgrade --no-cache
COPY --from=build /etc/nginx/conf.d/default.conf /etc/nginx/conf.d/default.conf
COPY --from=build /usr/share/nginx/html/ /usr/share/nginx/html/
USER nginx
EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s --retries=5 \
  CMD wget -qO- http://127.0.0.1:8080/health || exit 1
