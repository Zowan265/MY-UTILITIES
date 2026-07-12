#!/bin/sh
set -e

# Render sets PORT (default 10000). Local Docker Compose uses 80.
export PORT="${PORT:-80}"
export NGINX_PORT="${PORT}"

envsubst '${NGINX_PORT}' \
  < /etc/nginx/sites-available/default.template \
  > /etc/nginx/sites-available/default

exec /usr/bin/supervisord -c /etc/supervisor/conf.d/supervisord.conf
