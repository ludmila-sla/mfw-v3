ROOT=$(cd "$(dirname "$0")" && pwd)
ENV_DIR=${MFW_ENV_DIR:-/etc/mfw}
S3_DIR=${MFW_S3_DIR:-/var/lib/mfw/s3}
[ -f "$ENV_DIR/financial.env" ] || { echo "missing env file: $ENV_DIR/financial.env" >&2; exit 1; }
export PGPASSWORD="$(grep '^MFW_PG_PASSWORD=' "$ENV_DIR/financial.env" | cut -d= -f2-)"
