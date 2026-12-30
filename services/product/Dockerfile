# ---- Stage 1: install production dependencies only ----
FROM node:22-alpine3.25 AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund \
 && npm cache clean --force

# ---- Stage 2: runtime on plain Alpine with just the node binary ----
# node:22-alpine also carries npm, yarn, corepack and headers we never use at runtime.
# Keep the Alpine version the same as stage 1 so node's shared libraries match.
FROM alpine:3.25
RUN apk upgrade --no-cache
COPY --from=build /usr/local/bin/node /usr/local/bin/node
COPY --from=build /usr/lib/libstdc++.so.6* /usr/lib/libgcc_s.so.1 /usr/lib/
RUN addgroup -g 1000 node && adduser -u 1000 -G node -s /bin/sh -D node

WORKDIR /app
ENV NODE_ENV=production
# Copy only what the service needs at runtime, owned by the non-root user.
COPY --chown=node:node --from=build /app/node_modules ./node_modules
COPY --chown=node:node package.json ./
COPY --chown=node:node src ./src

# The version tag, set by Jenkins (--build-arg APP_VERSION=...). Last, so a new version doesn't rebuild the layers above.
ARG APP_VERSION=dev
ENV APP_VERSION=$APP_VERSION

USER node
EXPOSE 3002
HEALTHCHECK --interval=10s --timeout=3s --retries=5 \
  CMD wget -qO- http://127.0.0.1:3002/health || exit 1
CMD ["node", "src/server.js"]
