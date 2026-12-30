# ---- Stage 1: put the config and the site in place, and check the config ----
FROM nginx:1.30.9-alpine AS build
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY public/ /usr/share/nginx/html/
# A broken nginx.conf fails the build here instead of at runtime.
RUN nginx -t

# ---- Stage 2: runtime, non-root nginx listening on 8080 ----
FROM nginx:1.30.9-alpine
# Official nginx image: the ready-made non-root image (nginx-unprivileged) has no version with the 1.30.7+ security fixes yet.
# So we prepare non-root ourselves: newest Alpine fixes, pid file in /tmp, cache folder owned by nginx.
RUN apk upgrade --no-cache \
 && sed -i -e '/^user /d' -e 's#^pid .*#pid /tmp/nginx.pid;#' /etc/nginx/nginx.conf \
 && grep -q '^pid /tmp/nginx.pid;' /etc/nginx/nginx.conf \
 && chown -R nginx:nginx /var/cache/nginx
COPY --from=build /etc/nginx/conf.d/default.conf /etc/nginx/conf.d/default.conf
COPY --from=build /usr/share/nginx/html/ /usr/share/nginx/html/
USER nginx
EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s --retries=5 \
  CMD wget -qO- http://127.0.0.1:8080/health || exit 1
