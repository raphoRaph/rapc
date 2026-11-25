#!/usr/bin/env bash
#   ./start.sh           -> build missing images, then start
#   ./start.sh --build   -> force rebuild of both images, then start
set -euo pipefail
cd "$(dirname "$0")"

DOCKER="docker"
if ! docker info >/dev/null 2>&1; then DOCKER="sudo docker"; fi

DB_IMAGE="alpine-mariadb"
APP_IMAGE="miniconda-apache-php"

FORCE=0
[[ "${1:-}" == "--build" ]] && FORCE=1

build() { # $1 = image tag, $2 = Dockerfile target
    if [[ $FORCE -eq 1 ]] || ! $DOCKER image inspect "$1" >/dev/null 2>&1; then
        echo ">> Building image $1 (target $2)"
        $DOCKER build --tag="$1" --target="$2" .
    else
        echo ">> Image $1 already exists (use --build to rebuild)"
    fi
}

build "$DB_IMAGE"  mariadb-config
build "$APP_IMAGE" apache-php-config

echo ">> Starting containers"
$DOCKER compose up -d

echo
echo "Application : http://localhost:8080/rapc/"
echo "phpMyAdmin  : http://localhost:8080/phpmyadmin  (root / root_pass)"
