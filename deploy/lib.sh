ROOT=$(cd "$(dirname "$0")" && pwd)
ENV_FILE=${MFW_ENV_FILE:-$ROOT/production.env}
[ -f "$ENV_FILE" ] || { echo "missing env file: $ENV_FILE" >&2; exit 1; }

compose() {
    docker compose --env-file "$ENV_FILE" -f "$ROOT/compose.yaml" "$@"
}
