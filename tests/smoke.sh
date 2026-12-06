#!/usr/bin/env bash
# Copyright 2026 Rubén Domínguez. SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
if [[ ${TEST_AUTH:-0} == 1 && ( ${TEST_RESTORE:-0} != 1 || ${TEST_CADDY:-0} != 1 || -z ${PACKAGING_PLAYWRIGHT_MODULE:-} ) ]]; then
    echo 'TEST_AUTH=1 requires make integration with Caddy and PACKAGING_PLAYWRIGHT_MODULE.' >&2
    exit 2
fi
# shellcheck source=tests/fixture.sh
source tests/fixture.sh
scratch=$(mktemp -d)
project="sp-smoke-${scratch##*.}"
project=${project,,}
restore_project="$project-restore"
export DB_PASSWORD_FILE="$scratch/password" DB_ROOT_PASSWORD_FILE="$scratch/root"
export SYSPASS_BIND=127.0.0.1 SYSPASS_PORT=0 COMPOSE_DISABLE_ENV_FILE=1
export SYSPASS_HTTPS_ONLY=0
export PACKAGING_CADDY_CONFIG="$scratch/Caddyfile"
compose_project() { docker compose -f compose.yaml -f compose.override.yaml --project-name "$@"; }
compose() { compose_project "$project" "$@"; }
compose_proxy() {
    compose_project "$restore_project" -f tests/compose.caddy.yaml "$@"
}
cleanup() {
    local status=$?
    trap - EXIT
    compose down --volumes -t 10 >/dev/null || status=1
    if [[ ${TEST_CADDY:-0} == 1 ]]; then
        compose_proxy down --volumes -t 10 >/dev/null || status=1
    elif [[ ${TEST_RESTORE:-0} == 1 ]]; then
        compose_project "$restore_project" down --volumes -t 10 >/dev/null || status=1
    fi
    rm -rf -- "$scratch" || status=1
    exit "$status"
}
trap 'rm -rf -- "$scratch"' EXIT
openssl rand -hex 32 > "$DB_PASSWORD_FILE"
openssl rand -hex 32 > "$DB_ROOT_PASSWORD_FILE"
if [[ ${TEST_RESTORE:-0} == 1 ]]; then
    prepare_fixture
fi
docker info >/dev/null
trap cleanup EXIT
trap 'printf "Packaging test failed at line %s.\n" "$LINENO" >&2' ERR

compose up -d --wait --wait-timeout 180
compose exec -T app test ! -e app/config/config.xml
http() { compose exec -T app curl -fsS --max-time 10 "$@"; }
http --location --max-redirs 3 http://127.0.0.1:8080/ | grep -F 'name="adminlogin"' > /dev/null
http http://127.0.0.1:8080/public/js/app-main.min.js > /dev/null
http http://127.0.0.1:8080/app/modules/web/themes/material-blue/js/app-theme.min.js > /dev/null
for path in .env cli.php vendor/autoload.php app/config/config.xml app/resources/actions.yaml schemas/dbstructure.sql; do
    status=$(compose exec -T app curl -sS -o /dev/null -w '%{http_code}' "http://127.0.0.1:8080/$path")
    [[ "$status" == 403 || "$status" == 404 ]]
done
# shellcheck disable=SC2016
compose exec -T app sh -ec 'test "$(id -u)" = 33 && test ! -w index.php && ! command -v composer && ! command -v npm && ! command -v mount'
compose exec -T app php cli.php list | grep 'sp:install' > /dev/null

# Pass the scoped DB secret via stdin and export it only within this CLI process.
# shellcheck disable=SC2016
if ! { cat "$DB_PASSWORD_FILE" && fixture_install_credentials; } |
    compose exec -T app sh -ec '
    IFS= read -r DATABASE_PASSWORD
    IFS= read -r ADMIN_LOGIN
    IFS= read -r ADMIN_PASSWORD
    IFS= read -r MASTER_PASSWORD
    export DATABASE_PASSWORD ADMIN_LOGIN
    export ADMIN_PASSWORD MASTER_PASSWORD DATABASE_HOST=db DATABASE_NAME=syspass
    export DATABASE_USER=syspass HOSTING_MODE=1 INSTALL=1 FORCE_INSTALL=1 LANGUAGE=en_US
    exec php cli.php sp:install
' > "$scratch/installer.log" 2>&1; then
    echo 'The CLI installer did not complete.' >&2
    grep -Eio 'Unable to connect to DB|Installation aborted|Master password too short|database structure|permission denied|unable to write|access denied|not installed|not found|already installed' "$scratch/installer.log" >&2 || true
    exit 1
fi
compose exec -T app test -s app/config/config.xml
if [[ ${TEST_RESTORE:-0} == 1 ]]; then
    run_fixture "$project" reset
fi
fingerprint=$(compose exec -T app sha256sum app/config/config.xml)
compose restart app db
compose up -d --wait --wait-timeout 180
compose up -d --force-recreate --no-deps --wait --wait-timeout 90 app
[[ $(compose exec -T app sha256sum app/config/config.xml) == "$fingerprint" ]]
http --location --max-redirs 3 "http://127.0.0.1:8080/index.php?r=login/index" | grep -F 'id="box-login"' > /dev/null
# PHP expands its own variables.
# shellcheck disable=SC2016
compose exec -T app php -r '
    foreach (["da" => "Kodeord", "fo" => "Loyniorð"] as $language => $translation) {
        if (setlocale(LC_ALL, "$language.utf8") === false) {
            fwrite(STDERR, "Missing locale: $language\n");
            exit(1);
        }
        putenv("LANGUAGE=$language");
        bindtextdomain("messages", getcwd() . "/app/locales");
        if (dgettext("messages", "Password") !== $translation) {
            fwrite(STDERR, "Missing translation: $language\n");
            exit(1);
        }
    }'
# A syntactically valid JSON-RPC call without authorization should yield an error.
compose exec -T app curl -sS --max-time 10 -H 'Content-Type: application/json' --data '{"jsonrpc":"2.0","method":"account/search","params":{"authToken":"invalid-packaging-token"},"id":1}' \
    http://127.0.0.1:8080/api.php | python3 -c 'import json,sys; reply = json.load(sys.stdin); assert reply.get("jsonrpc") == "2.0" and reply.get("id") == 1 and "error" in reply'
if [[ ${TEST_RESTORE:-0} == 1 ]]; then
    run_fixture "$project" verify
    compose stop app
    ./scripts/state.sh backup "$project" syspass "$scratch/backup"
    ./scripts/state.sh verify "$scratch/backup"
    compose_project "$restore_project" up -d --wait --wait-timeout 180 db
    ./scripts/state.sh restore "$restore_project" syspass "$scratch/backup" --confirm-empty-target
    compose_project "$restore_project" up -d --wait --wait-timeout 180
    [[ $(compose_project "$restore_project" exec -T app sha256sum app/config/config.xml) == "$fingerprint" ]]
    run_fixture "$restore_project" verify
    browser_origin=
    if [[ ${TEST_CADDY:-0} == 1 ]]; then
        login_path='/index.php?r=login/index'
        # Inspect the attribute only. Session identifiers stay in private scratch files.
        compose_project "$restore_project" exec -T app curl -fsS --max-time 10 \
            -D - -o /dev/null -H 'X-Forwarded-Proto: https' -H 'Http-Forwarded-Proto: https' \
            "http://127.0.0.1:8080$login_path" > "$scratch/headers"
        grep -qi '^Set-Cookie: PHPSESSID=' "$scratch/headers"
        if grep -Eqi '^Set-Cookie: PHPSESSID=.*;[[:space:]]*Secure([;[:space:]]|$)' "$scratch/headers"; then
            echo 'Forwarding headers changed the direct HTTP session cookie.' >&2
            exit 1
        fi

        sed -e 's/syspass\.example\.com/localhost/' \
            -e '/^localhost {/a\    tls internal' \
            -e 's/127\.0\.0\.1:8080/app:8080/' examples/Caddyfile > "$PACKAGING_CADDY_CONFIG"
        compose_proxy up -d --wait --wait-timeout 90
        endpoint=$(compose_proxy port proxy 443)
        browser_origin="https://localhost:${endpoint##*:}"
        for attempt in {1..20}; do
            if compose_proxy exec -T proxy cat /data/caddy/pki/authorities/local/root.crt \
                > "$scratch/caddy-ca.crt" 2>/dev/null &&
                curl -fsS --max-time 4 --cacert "$scratch/caddy-ca.crt" -D "$scratch/headers" \
                    -o "$scratch/login" "$browser_origin$login_path" 2>/dev/null; then
                break
            fi
            if (( attempt == 20 )); then
                echo 'The isolated Caddy TLS login endpoint did not become available.' >&2
                exit 1
            fi
            sleep 1
        done
        grep -Fq 'id="box-login"' "$scratch/login"
        grep -Eqi '^Set-Cookie: PHPSESSID=.*;[[:space:]]*Secure([;[:space:]]|$)' "$scratch/headers"
        curl -fsS --max-time 10 --cacert "$scratch/caddy-ca.crt" \
            "$browser_origin/index.php?r=bootstrap/getEnvironment" |
            python3 -c 'import json, sys; assert json.load(sys.stdin)["data"]["app_root"].rstrip("/") == sys.argv[1]' "$browser_origin"
        echo 'Caddy TLS served the login form and a Secure session cookie.'
    elif [[ -n ${PACKAGING_PLAYWRIGHT_MODULE:-} ]]; then
        endpoint=$(compose_project "$restore_project" port app 8080)
        browser_origin="http://127.0.0.1:${endpoint##*:}"
    fi
    if [[ -n ${PACKAGING_PLAYWRIGHT_MODULE:-} ]]; then
        browser_args=("$browser_origin" "$scratch/fixture/tests/ui/fixtures/e2e-fixture.json")
        if [[ ${TEST_AUTH:-0} == 1 ]]; then
            browser_args+=("$scratch/fixture/tests/ui/src/authenticator-code.cjs")
        fi
        node tests/browser.cjs "${browser_args[@]}"
    fi
fi
echo 'Packaging smoke checks passed.'
