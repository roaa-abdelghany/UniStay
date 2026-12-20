#!/bin/sh
# Nightly, on SERVER B: dump the database, keep 14 days here, and copy to Oracle Object Storage (free 20 GB).
# Cron: 0 3 * * *  /home/ubuntu/unistay/deploy/backup.sh
set -eu
cd "$(dirname "$0")"
mkdir -p backups
f="backups/unistay-$(date +%F).sql.gz"
docker compose -f server-b.compose.yml exec -T db pg_dump -U unistay unistay | gzip > "$f"
# Needs the OCI CLI set up once (`oci setup config`); BUCKET is your bucket's name.
[ -n "${BUCKET:-}" ] && oci os object put --bucket-name "$BUCKET" --file "$f" --force
find backups -name 'unistay-*.sql.gz' -mtime +14 -delete
