#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=upstream.env
source upstream.env
grep -Fx "ARG PHP_IMAGE=$PHP_IMAGE" Dockerfile >/dev/null
env -u COMPOSE_PROJECT_NAME COMPOSE_DISABLE_ENV_FILE=1 \
    docker compose -f compose.yaml -f compose.override.yaml config --format json | python3 -c '
import json, sys
model = json.load(sys.stdin)
assert model["name"] == "docker-syspass"
services = model["services"]
app, db = (services[name] for name in ("app", "db"))
assert app["read_only"]
assert app["cap_drop"] == ["ALL"]
assert app["depends_on"]["db"]["condition"] == "service_healthy"
assert not db.get("ports")
assert set(db["networks"]) == {"database"}
assert set(app["networks"]) == {"database", "frontend"}
'
docker compose -f compose.yaml config --services | grep -Fx app >/dev/null
entrypoint="$PWD/docker/entrypoint.sh"
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
cd "$scratch"
mkdir -p app/{config,backup,cache,temp} bin
export APACHE_RUN_DIR="$scratch/apache"
# Generate a stub that reads the runtime variable when executed.
# shellcheck disable=SC2016
printf '#!/bin/sh\ntest -d "$APACHE_RUN_DIR"\n' > bin/apache2-foreground
chmod +x bin/apache2-foreground
export PATH="$scratch/bin:$PATH"
printf sentinel > app/config/config.xml
"$entrypoint" apache2-foreground
"$entrypoint" apache2-foreground
[[ $(cat app/config/config.xml) == sentinel ]]
if SYSPASS_HTTPS_ONLY=true "$entrypoint" apache2-foreground > "$scratch/err" 2>&1; then
    echo 'Entrypoint accepted an invalid HTTPS-only setting.' >&2
    exit 1
fi
grep -F 'SYSPASS_HTTPS_ONLY must be 0 or 1' "$scratch/err"
rmdir app/cache
if "$entrypoint" apache2-foreground > "$scratch/err" 2>&1; then
    echo 'Entrypoint succeeded with a missing writable path.' >&2
    exit 1
fi
grep -F 'writable directory required: app/cache' "$scratch/err"
