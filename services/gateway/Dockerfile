# STRATA gateway: nginx serving the static site and proxying /api to the services.
# Uses the unprivileged nginx image, so the container runs as a non-root user (uid 101)
# and listens on 8080 inside the container.

# Stage 1: assemble the site and check the nginx config is valid
FROM nginxinc/nginx-unprivileged:1.27-alpine AS build
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY public/ /usr/share/nginx/html/
RUN nginx -t

# Stage 2: runtime image with only the checked config and site
FROM nginxinc/nginx-unprivileged:1.27-alpine
COPY --from=build /etc/nginx/conf.d/default.conf /etc/nginx/conf.d/default.conf
COPY --from=build /usr/share/nginx/html/ /usr/share/nginx/html/
USER nginx
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=3s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/health || exit 1
