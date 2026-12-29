#!/bin/sh
set -eu
. "$(dirname "$0")/lib.sh"
SOURCE=$(cd "${1:?usage: restore.sh <backup-directory>}" && pwd)
(cd "$SOURCE" && sha256sum --check --quiet SHA256SUMS)

compose up -d --wait mongo postgres

COLLECTIONS=$(compose exec -T mongo mongosh --quiet --eval "db.getSiblingDB('mfw').getCollectionNames().length")
TABLES=$(compose exec -T postgres psql -U postgres -d mfw_financial -tAc "SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public'")
FILES=$(compose run --rm --no-deps -T --entrypoint sh s3 -c 'find /data -type f | wc -l' < /dev/null)
if [ "$COLLECTIONS $TABLES $FILES" != "0 0 0" ] && [ "${MFW_RESTORE_OVERWRITE:-}" != "yes" ]; then
    echo "target already holds data; set MFW_RESTORE_OVERWRITE=yes to replace it" >&2
    exit 1
fi

compose stop proxy web core financial
compose exec -T mongo mongorestore --quiet --drop --oplogReplay --archive --gzip < "$SOURCE/mongo.archive.gz"
compose exec -T postgres pg_restore -U postgres --dbname=mfw_financial --clean --if-exists --single-transaction < "$SOURCE/postgres.dump"

compose stop s3
compose run --rm --no-deps -T --entrypoint sh s3 -c 'find /data -mindepth 1 -delete && tar -xzf - -C /data' < "$SOURCE/s3.tar.gz"

compose up -d
