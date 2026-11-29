# syntax=docker/dockerfile:1
# Frontend image: the Angular app served by nginx, which is also the gateway to both APIs.
# Built from this folder: docker build -t carhub-frontend:<version> cars-frontend

# ---------- 1. Build stage: Node compiles Angular ----------
FROM node:22-alpine AS build
WORKDIR /src

# Dependencies first, from the lock file: the layer is reused until package*.json changes.
COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci

COPY . .
RUN npm run build

# ---------- 2. Runtime stage: only nginx and the built files ----------
# The unprivileged variant runs as the "nginx" user and listens on 8080 instead of 80,
# because a non-root process cannot open ports below 1024.
FROM nginxinc/nginx-unprivileged:1.28-alpine

# Where the APIs are. Compose service names by default; change them without rebuilding.
ENV CARS_API_URL=http://cars-api:8082 \
    USERS_API_URL=http://users-api:8081

COPY nginx/default.conf.template /etc/nginx/templates/default.conf.template
COPY nginx/security-headers.conf /etc/nginx/snippets/security-headers.conf
COPY --from=build /src/dist/cars-frontend/browser/ /usr/share/nginx/html/

EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
    CMD wget -qO- http://127.0.0.1:8080/health >/dev/null || exit 1
