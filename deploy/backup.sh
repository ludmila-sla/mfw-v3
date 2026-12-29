#!/bin/sh
set -eu
. "$(dirname "$0")/lib.sh"
umask 077
TARGET=${1:-$ROOT/backups/$(date -u +%Y%m%dT%H%M%SZ)}
mkdir -p "$TARGET"

compose exec -T mongo mongodump --quiet --oplog --archive --gzip > "$TARGET/mongo.archive.gz"
compose exec -T postgres pg_dump -U postgres --format=custom mfw_financial > "$TARGET/postgres.dump"

compose stop s3
trap 'compose start s3' EXIT
compose run --rm --no-deps -T --entrypoint tar s3 -czf - -C /data . > "$TARGET/s3.tar.gz"

(cd "$TARGET" && sha256sum mongo.archive.gz postgres.dump s3.tar.gz > SHA256SUMS)
echo "$TARGET"
