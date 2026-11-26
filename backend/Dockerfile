# syntax=docker/dockerfile:1

# ---- Stage 1: production dependencies only ----
FROM node:24-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json* ./
RUN --mount=type=cache,target=/root/.npm \
    npm install --omit=dev --no-audit --no-fund

# ---- Stage 2: runtime ----
FROM node:24-alpine
# Apply Alpine security updates (fixes CVEs in the base image), then remove the package managers
# bundled with node:24-alpine (npm, npx, corepack, yarn). The app runs with plain `node`; dependencies
# are installed in the deps stage. npm's own bundled modules (undici, brace-expansion) carried HIGH
# CVEs (trivy-triage T-01..T-06), and removing unused tooling also shrinks the attack surface.
# Runs as root, before USER node.
RUN apk upgrade --no-cache \
 && rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack \
           /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack \
           /usr/local/bin/yarn /usr/local/bin/yarnpkg /opt/yarn-*
ARG APP_VERSION=1.0.0
ENV NODE_ENV=production \
    PORT=8080 \
    APP_VERSION=${APP_VERSION}
LABEL org.opencontainers.image.title="opsflow-backend" \
      org.opencontainers.image.version="${APP_VERSION}"
WORKDIR /app
COPY --from=deps --chown=node:node /app/node_modules ./node_modules
COPY --chown=node:node package.json ./
COPY --chown=node:node src ./src
USER node
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s \
  CMD wget -qO- http://127.0.0.1:8080/health/live >/dev/null 2>&1 || exit 1
CMD ["node", "src/server.js"]