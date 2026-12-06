#!/usr/bin/env bash
# Copyright 2026 Rubén Domínguez. SPDX-License-Identifier: GPL-3.0-or-later
# Sourced by the packaging test. Fixture material stays in its scratch area.

prepare_fixture() (
    local fixture_path=tests/ui/fixtures
    ./scripts/extract-upstream.sh "${scratch:?}/fixture" \
        "$fixture_path/seed.php" "$fixture_path/e2e-fixture.json" tests/ui/src/authenticator-code.cjs
    # Run the unmodified upstream script with the packaged application root.
    printf '<?php define("APP_ROOT", "/opt/syspass");\n' > "${scratch:?}/fixture/app-root.php"
    python3 - "${scratch:?}/fixture/$fixture_path/e2e-fixture.json" <<'PY'
import json
from pathlib import Path
import secrets
import sys

path = Path(sys.argv[1])
fixture = json.loads(path.read_text())
admin = fixture["credentials"]["admin"]
admin["password"] = secrets.token_hex(24)
admin["masterPassword"] = secrets.token_hex(24)
path.write_text(json.dumps(fixture))
PY
)

fixture_install_credentials() {
    if [[ ${TEST_RESTORE:-0} == 1 ]]; then
        python3 - "${scratch:?}/fixture/tests/ui/fixtures/e2e-fixture.json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as stream:
    admin = json.load(stream)["credentials"]["admin"]
for field in ("login", "password", "masterPassword"):
    value = admin[field]
    if not value or "\n" in value or "\r" in value:
        sys.exit("Invalid upstream installer fixture field.")
    print(value)
PY
    else
        printf '%s\n' package_admin
        openssl rand -hex 24
        openssl rand -hex 24
    fi
}

run_fixture() {
    local target_project=$1 mode=$2
    case "$mode" in
        reset|verify) ;;
        *) printf 'Invalid fixture mode.\n' >&2; return 2 ;;
    esac
    # shellcheck disable=SC2016
    if ! { cat "$DB_PASSWORD_FILE" && tar -cf - -C "${scratch:?}/fixture" .; } |
        compose_project "$target_project" exec -T app sh -ec '
            IFS= read -r DATABASE_PASSWORD
            export DATABASE_PASSWORD DATABASE_HOST=db DATABASE_NAME=syspass DATABASE_USER=syspass
            export CONFIG_FILE=/opt/syspass/app/config/config.xml
            work=$(mktemp -d)
            trap '\''rm -rf -- "$work"'\'' EXIT
            tar -xf - -C "$work"
            ln -s /opt/syspass/lib "$work/lib"
            php -d "auto_prepend_file=$work/app-root.php" "$work/tests/ui/fixtures/seed.php" "--$1"
        ' fixture "$mode" > "${scratch:?}/fixture-$mode.log" 2>&1; then
        printf 'Upstream fixture %s failed.\n' "$mode" >&2
        return 1
    fi
    printf 'Upstream fixture %s passed.\n' "$mode"
}
