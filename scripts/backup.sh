#!/usr/bin/env bash
# Backup of a Docker install: the database and the uploaded files, into ./backups (or $BACKUP_DIR).
# Run from the repository root on the server, e.g. every night from cron:
#   0 2 * * * cd /opt/agripilot && ./scripts/backup.sh >> backups/backup.log 2>&1
# Keeps the last $BACKUP_KEEP_DAYS days (14 by default). TOTP_ENC_KEY (.env) is NOT in the backup: keep a copy
# of .env somewhere safe, without it the two-factor secrets of the database cannot be read.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
DIR="${BACKUP_DIR:-$ROOT/backups}"
KEEP="${BACKUP_KEEP_DAYS:-14}"
STAMP="$(date +%Y%m%d-%H%M%S)"
mkdir -p "$DIR"
umask 077

docker compose exec -T db pg_dump -U agripilot -Fc agripilot > "$DIR/agripilot-$STAMP.dump.part"
mv "$DIR/agripilot-$STAMP.dump.part" "$DIR/agripilot-$STAMP.dump"
docker compose exec -T api tar czf - -C /app/uploads . > "$DIR/uploads-$STAMP.tgz.part"
mv "$DIR/uploads-$STAMP.tgz.part" "$DIR/uploads-$STAMP.tgz"

find "$DIR" -maxdepth 1 -type f \( -name 'agripilot-*.dump' -o -name 'uploads-*.tgz' -o -name '*.part' \) -mtime "+$KEEP" -delete
echo "$(date -Is) sauvegarde terminée : $DIR/agripilot-$STAMP.dump, $DIR/uploads-$STAMP.tgz"
