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

# Create the rapc_bd database + rapc_user (rapc_bd.sql) if not done yet
DB_CONTAINER="mariadb_c"
SQL="$DOCKER exec -i $DB_CONTAINER mariadb -uroot -proot_pass"

echo ">> Waiting for MariaDB to be ready"
for i in $(seq 1 30); do
    if $SQL -e "SELECT 1" >/dev/null 2>&1; then break; fi
    if [[ $i -eq 30 ]]; then echo "!! MariaDB did not start" >&2; exit 1; fi
    sleep 1
done

if [[ -z "$($SQL -N -e "SHOW DATABASES LIKE 'rapc_bd'")" ]]; then
    echo ">> Importing rapc_bd.sql (database rapc_bd + user rapc_user)"
    $SQL < rapc_bd.sql
else
    echo ">> Database rapc_bd already exists"
fi

echo
echo "Application : http://localhost:8080/rapc/"
echo "phpMyAdmin  : http://localhost:8080/phpmyadmin  (root / root_pass)"
