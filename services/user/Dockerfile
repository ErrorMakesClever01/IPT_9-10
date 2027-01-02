# Stage 1: Install dependencies
FROM node:22-alpine AS deps

WORKDIR /app

COPY package*.json ./

RUN npm ci --omit=dev


# Stage 2: Run the application
FROM node:22-alpine

# Update Alpine security packages
RUN apk upgrade --no-cache

# Update npm bundled dependencies
RUN npm install -g npm@latest

WORKDIR /app

ENV NODE_ENV=production

# Copy application dependencies
COPY --from=deps --chown=node:node /app/node_modules ./node_modules

# Copy application files
COPY --chown=node:node package*.json ./
COPY --chown=node:node src ./src

# Run as non-root user
USER node

EXPOSE 3001

# Container health check
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=5 \
  CMD wget -qO- http://127.0.0.1:3001/health || exit 1

# Start the service
CMD ["node", "src/server.js"]
