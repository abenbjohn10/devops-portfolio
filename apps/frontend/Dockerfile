# syntax=docker/dockerfile:1
# hadolint ignore=DL3008,DL3016

# ── Stage 1: (optional) Node build stage ─────────────────────────────────────
# This project uses vanilla JS so no build step is needed,
# but the stage is here to show the pattern for future React/Vue use.
FROM node:20-alpine AS builder

WORKDIR /build

# If you had a package.json: COPY package*.json . && npm ci && npm run build
# For now, just copy static files
COPY src/ ./dist/

# ── Stage 2: Nginx runtime ────────────────────────────────────────────────────
FROM nginx:1.27-alpine AS runtime

LABEL org.opencontainers.image.title="taskmanager-frontend" \
      org.opencontainers.image.description="Nginx frontend for TaskManager" \
      org.opencontainers.image.source="https://github.com/abenbjohn10/devops-portfolio"

# Remove default nginx content
RUN rm -rf /usr/share/nginx/html/*

# Copy static assets from builder
COPY --from=builder /build/dist /usr/share/nginx/html

# Copy custom nginx config
COPY nginx.conf /etc/nginx/nginx.conf

EXPOSE 80

HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
    CMD wget -qO- http://localhost/nginx-health || exit 1

CMD ["nginx", "-g", "daemon off;"]
