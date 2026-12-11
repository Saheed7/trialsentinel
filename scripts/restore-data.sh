#!/usr/bin/env bash
# Restores ./restore (from export-data.ps1) into the production stack on the server, after
# checking the checksums. Same steps as restore-data.ps1.
#   ./scripts/restore-data.sh .env.prod
set -euo pipefail
ENV_FILE="${1:-.env.prod}"
DIR="${DIR:-restore}"
COLLECTION="${COLLECTION:-trialsentinel_chunks}"
PG_USER="${PG_USER:-trialsentinel}"
PG_DB="${PG_DB:-trialsentinel}"
compose() { docker compose -f compose.prod.yml --env-file "$ENV_FILE" "$@"; }

# tr: the checksum file is written on Windows, so it may have CRLF line endings.
(cd "$DIR" && tr -d '\r' < SHA256SUMS | sha256sum -c -)

compose up -d --wait postgres qdrant redis
compose cp "$DIR/trialsentinel.dump" postgres:/tmp/trialsentinel.dump
compose exec -T postgres pg_restore -U "$PG_USER" -d "$PG_DB" --clean --if-exists --no-owner \
  /tmp/trialsentinel.dump

compose run --rm --no-deps migrate python -c "
import httpx
r = httpx.put('http://qdrant:6333/collections/${COLLECTION}/snapshots/recover?wait=true',
              json={'location': 'file:///qdrant/snapshots/restore/${COLLECTION}.snapshot'},
              timeout=900)
print(r.status_code, r.text[:300])
r.raise_for_status()
"

compose up -d --wait
echo "Restored. Check: curl -s http://127.0.0.1:8000/readyz"
