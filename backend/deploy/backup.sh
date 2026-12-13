#!/usr/bin/env bash
# Nightly database backup (cron: 0 3 * * *). Keeps 14 days on the VM; copy off the VM with OCI Object Storage.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p backups
docker compose exec -T db pg_dump -U unistay -Fc unistay > "backups/unistay-$(date +%F).dump"
find backups -name '*.dump' -mtime +14 -delete
