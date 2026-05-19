# Multi-stage Dockerfile for My Utilities App

# =================================
# Stage 1: Build Frontend
# =================================
FROM node:20-alpine AS frontend-builder

WORKDIR /app/frontend

COPY frontend/package.json frontend/package-lock.json frontend/.npmrc ./

RUN npm ci

COPY frontend/ ./

ARG REACT_APP_BACKEND_URL
ENV REACT_APP_BACKEND_URL=${REACT_APP_BACKEND_URL}

RUN if [ -z "$REACT_APP_BACKEND_URL" ]; then \
      echo "ERROR: REACT_APP_BACKEND_URL build arg is required (e.g. https://yourdomain.com)"; \
      exit 1; \
    fi

RUN npm run build

# =================================
# Stage 2: Backend + Serve Frontend
# =================================
FROM python:3.11-slim

WORKDIR /app

RUN apt-get update && apt-get install -y \
    nginx \
    supervisor \
    && rm -rf /var/lib/apt/lists/*

COPY backend/requirements.txt ./backend/
RUN pip install --no-cache-dir -r backend/requirements.txt

COPY backend/ ./backend/

COPY --from=frontend-builder /app/frontend/build ./frontend/build

COPY deployment/nginx.conf /etc/nginx/sites-available/default
COPY deployment/supervisord.conf /etc/supervisor/conf.d/supervisord.conf

ENV ENV=production
ENV PYTHONPATH=/app/backend

EXPOSE 80

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1/health')" || exit 1

CMD ["/usr/bin/supervisord", "-c", "/etc/supervisor/conf.d/supervisord.conf"]
