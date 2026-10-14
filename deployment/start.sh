#!/bin/sh
set -e

# Render sets PORT (default 10000). Local Docker Compose uses 80.
export PORT="${PORT:-80}"
export NGINX_PORT="${PORT}"
export SITE_DOMAIN="${SITE_DOMAIN:-utilities.mw}"
export GOOGLE_CLIENT_ID="${GOOGLE_CLIENT_ID:-85258223530-o1ckmnks10uguqkjp5kbv92o5e33bpuu.apps.googleusercontent.com}"

envsubst '${NGINX_PORT} ${SITE_DOMAIN}' \
    < /etc/nginx/sites-available/default.template \
    > /etc/nginx/sites-available/default

exec /usr/bin/supervisord -c /etc/supervisor/conf.d/supervisord.conf
