#!/bin/sh
set -eu
. "$(dirname "$0")/lib.sh"
SOURCE=$(cd "${1:?usage: restore.sh <backup-directory>}" && pwd)
(cd "$SOURCE" && sha256sum --check --quiet SHA256SUMS)

COLLECTIONS=$(mongosh --quiet --eval "db.getSiblingDB('mfw').getCollectionNames().length")
TABLES=$(psql -h 127.0.0.1 -U postgres -d mfw_financial -tAc "SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public'")
FILES=$(find "$S3_DIR" -type f | wc -l)
if [ "$COLLECTIONS $TABLES $FILES" != "0 0 0" ] && [ "${MFW_RESTORE_OVERWRITE:-}" != "yes" ]; then
    echo "target already holds data; set MFW_RESTORE_OVERWRITE=yes to replace it" >&2
    exit 1
fi

systemctl stop mfw-web mfw-core mfw-financial
mongorestore --quiet --drop --oplogReplay --archive --gzip < "$SOURCE/mongo.archive.gz"
pg_restore -h 127.0.0.1 -U postgres --dbname=mfw_financial --clean --if-exists --single-transaction < "$SOURCE/postgres.dump"

systemctl stop mfw-s3
find "$S3_DIR" -mindepth 1 -delete
tar -xzf - -C "$S3_DIR" < "$SOURCE/s3.tar.gz"
chown -R mfw:mfw "$S3_DIR"

systemctl start mfw-s3 mfw-core mfw-financial mfw-web
