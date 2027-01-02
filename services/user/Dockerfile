
# Stage 1: Install dependencies
FROM node:22-alpine AS deps

WORKDIR /app

COPY package*.json ./

RUN npm ci --omit=dev


# Stage 2: Run the application
FROM node:22-alpine
RUN apk upgrade --no-cache

WORKDIR /app

ENV NODE_ENV=production

# Copy dependencies from the first stage
COPY --from=deps --chown=node:node /app/node_modules ./node_modules

# Copy application files
COPY --chown=node:node package*.json ./
COPY --chown=node:node src ./src

# Run as a non-root user
USER node

# Application port
EXPOSE 3001

# Container health check
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=5 \
  CMD wget -qO- http://127.0.0.1:3001/health || exit 1

# Start the service
CMD ["node", "src/server.js"]
