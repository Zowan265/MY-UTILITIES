#!/usr/bin/env bash
# Dump MongoDB for scheduled backups (cron-friendly).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BACKUP_DIR="${BACKUP_DIR:-$ROOT/backups/mongodb}"
RETENTION_DAYS="${RETENTION_DAYS:-14}"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"

if [[ -f "$ROOT/.env" ]]; then
  # shellcheck disable=SC1091
  set -a && source "$ROOT/.env" && set +a
fi

MONGO_URL="${MONGO_URL:-mongodb://localhost:27017}"
DB_NAME="${DB_NAME:-myutilities}"
mkdir -p "$BACKUP_DIR"

OUTPUT="$BACKUP_DIR/${DB_NAME}_${TIMESTAMP}.archive"
echo "Backing up $DB_NAME to $OUTPUT"

if command -v docker >/dev/null 2>&1 && docker compose ps mongodb >/dev/null 2>&1; then
  docker compose exec -T mongodb mongodump \
    --archive \
    --gzip \
    --db="$DB_NAME" > "$OUTPUT"
else
  mongodump --uri="$MONGO_URL" --archive="$OUTPUT" --gzip --db="$DB_NAME"
fi

find "$BACKUP_DIR" -name "*.archive" -mtime +"$RETENTION_DAYS" -delete
echo "Backup complete. Retention: ${RETENTION_DAYS} days."
