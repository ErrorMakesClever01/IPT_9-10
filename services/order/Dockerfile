# Use Node.js 22 lightweight Alpine image
FROM node:22-alpine

# Set working directory
WORKDIR /app

# Copy package configuration
COPY package*.json ./

# Install application dependencies
RUN npm install --omit=dev

# Copy application source code
COPY . .

# Set environment
ENV NODE_ENV=production
ENV PORT=3003

# Document application port
EXPOSE 3003

# Run as non-root user
USER node

# Start Order Service
CMD ["npm", "start"]
