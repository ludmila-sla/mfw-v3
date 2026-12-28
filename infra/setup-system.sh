#!/bin/sh
set -eu
if [ "$(id -u)" -ne 0 ]; then
  echo "Execute como root: pkexec sh $0 ou sudo sh $0" >&2
  exit 1
fi
systemctl enable --now docker
docker info >/dev/null
