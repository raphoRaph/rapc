#!/usr/bin/env bash
#   ./stop.sh          -> kill + remove containers and network (database volume kept)
#   ./stop.sh --purge  -> also remove the database volume (end of session on university PCs)
set -euo pipefail
cd "$(dirname "$0")"

DOCKER="docker"
if ! docker info >/dev/null 2>&1; then DOCKER="sudo docker"; fi

echo ">> Killing containers"
$DOCKER compose kill

if [[ "${1:-}" == "--purge" ]]; then
    echo ">> Removing containers, network and database volume"
    $DOCKER compose down --volumes --remove-orphans
else
    echo ">> Removing containers and network (database volume kept)"
    $DOCKER compose down --remove-orphans
fi
