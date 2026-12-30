#!/bin/sh
set -eu
. "$(dirname "$0")/lib.sh"
umask 077
TARGET=${1:-$ROOT/backups/$(date -u +%Y%m%dT%H%M%SZ)}
mkdir -p "$TARGET"

mongodump --quiet --oplog --archive --gzip > "$TARGET/mongo.archive.gz"
pg_dump -h 127.0.0.1 -U postgres --format=custom mfw_financial > "$TARGET/postgres.dump"

systemctl stop mfw-s3
trap 'systemctl start mfw-s3' EXIT
tar -czf - -C "$S3_DIR" . > "$TARGET/s3.tar.gz"

(cd "$TARGET" && sha256sum mongo.archive.gz postgres.dump s3.tar.gz > SHA256SUMS)
echo "$TARGET"
