#!/bin/sh
# Monta uma versão em /opt/mfw/releases e passa a usá-la. Uso: sudo deploy/release.sh <versao>
set -eu
VERSION=${1:?uso: release.sh <versao>}
SOURCE=$(cd "$(dirname "$0")/.." && pwd)
TARGET=/opt/mfw/releases/$VERSION
[ ! -e "$TARGET" ] || { echo "versão já existe: $TARGET" >&2; exit 1; }
umask 022
mkdir -p "$TARGET"
tar -C "$SOURCE" -cf - --exclude=node_modules --exclude=_build --exclude=.next \
    package.json pnpm-lock.yaml pnpm-workspace.yaml apps/web packages services |
    tar -C "$TARGET" -xf -

(cd "$TARGET" && pnpm install --frozen-lockfile --filter web... && pnpm --filter web build)
(cd "$TARGET/services/core" && rebar3 compile)
(cd "$TARGET/services/financial" && rebar3 compile)
chown -R mfw:mfw "$TARGET/apps/web/.next"

ln -sfn "$TARGET" /opt/mfw/current
systemctl restart mfw-core mfw-financial mfw-web
echo "$TARGET"
