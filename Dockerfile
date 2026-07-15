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
ARG REACT_APP_GOOGLE_CLIENT_ID=85258223530-o1ckmnks10uguqkjp5kbv92o5e33bpuu.apps.googleusercontent.com
ENV REACT_APP_BACKEND_URL=${REACT_APP_BACKEND_URL}
ENV REACT_APP_GOOGLE_CLIENT_ID=${REACT_APP_GOOGLE_CLIENT_ID}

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
    gettext-base \
    && rm -rf /var/lib/apt/lists/*

COPY backend/requirements.txt ./backend/
RUN pip install --no-cache-dir -r backend/requirements.txt

COPY backend/ ./backend/

COPY --from=frontend-builder /app/frontend/build ./frontend/build

COPY deployment/nginx.conf.template /etc/nginx/sites-available/default.template
COPY deployment/supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY deployment/start.sh /app/deployment/start.sh
RUN chmod +x /app/deployment/start.sh

ENV ENV=production
ENV PYTHONPATH=/app/backend
ENV GOOGLE_CLIENT_ID=85258223530-o1ckmnks10uguqkjp5kbv92o5e33bpuu.apps.googleusercontent.com

EXPOSE 10000

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD sh -c 'python -c "import os,urllib.request; p=os.environ.get(\"PORT\",\"80\"); urllib.request.urlopen(f\"http://127.0.0.1:{p}/health\")"' || exit 1

CMD ["/app/deployment/start.sh"]
