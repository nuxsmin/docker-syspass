#!/usr/bin/env bash
# Copyright 2026, Rubén Domínguez and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }

usage() {
    cat <<'HELP'
Usage from the distribution checkout:
  scripts/state.sh backup PROJECT SCHEMA BACKUP_DIRECTORY
  scripts/state.sh verify BACKUP_DIRECTORY
  scripts/state.sh restore PROJECT SCHEMA BACKUP_DIRECTORY --confirm-empty-target

Backup requires a stopped app. Restore requires a new project with a running db,
empty app volumes and an empty schema. Both use the bundled Compose database.
HELP
}

verify() {
    python3 - "$1" <<'PY'
import hashlib
import pathlib
import re
import sys
import tarfile

root = pathlib.Path(sys.argv[1])
expected = {"database.sql", "app.tar", "source"}
try:
    manifest = root / "SHA256SUMS"
    if not manifest.is_file() or manifest.is_symlink() or manifest.stat().st_size > 1024:
        raise ValueError
    seen = set()
    for line in manifest.read_text(encoding="ascii").splitlines():
        digest, name = line.split("  ", 1)
        if name not in expected or name in seen:
            raise ValueError
        path = root / name
        if not path.is_file() or path.is_symlink() or path.stat().st_size == 0:
            raise ValueError
        with path.open("rb") as stream:
            actual = hashlib.sha256()
            for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                actual.update(chunk)
        if actual.hexdigest() != digest:
            raise ValueError
        seen.add(name)
    if seen != expected:
        raise ValueError
    source = root / "source"
    if source.stat().st_size > 512 or not re.fullmatch(
        r"[a-z0-9][a-z0-9_-]*\n[A-Za-z0-9_]+\n", source.read_text(encoding="ascii")
    ):
        raise ValueError

    with tarfile.open(root / "app.tar", "r:") as archive:
        members = set()
        for member in archive:
            parts = member.name.rstrip("/").split("/")
            if (
                parts[0] not in {"config", "backup"}
                or any(part in {"", ".", ".."} for part in parts)
                or not (member.isdir() or member.isfile())
                or (len(parts) == 1 and not member.isdir())
                or member.name.rstrip("/") in members
            ):
                raise ValueError
            members.add(member.name.rstrip("/"))
        for directory in ("config", "backup"):
            if not archive.getmember(directory).isdir():
                raise ValueError
        if not archive.getmember("config/config.xml").isfile():
            raise ValueError
except (OSError, UnicodeError, ValueError, tarfile.TarError, KeyError):
    sys.exit("Backup failed verification or contains an unsupported archive entry.")
PY
}

database() {
    # Expand database connection variables inside the database container.
    # shellcheck disable=SC2016
    if ! "${compose[@]}" exec -T db bash -euc '
        mode=$1
        schema=$2
        test "$schema" = "${MARIADB_DATABASE:?}"
        username=${MARIADB_USER:?}
        [[ "$username" =~ ^[a-zA-Z0-9_]+$ ]]
        password=$(cat -- "${MARIADB_PASSWORD_FILE:?}")
        [[ -n "$password" && "$password" != *$'\''\n'\''* && "$password" != *$'\''\r'\''* ]]
        password=${password//\\/\\\\}
        password=${password//\"/\\\"}
        umask 077
        option_file=$(mktemp)
        trap '\''rm -f -- "$option_file"'\'' EXIT
        printf "[client]\nuser=%s\npassword=\"%s\"\n" "$username" "$password" > "$option_file"
        unset password
        options=(--defaults-file="$option_file" --protocol=tcp --host=127.0.0.1)
        case "$mode" in
            count)
                mariadb "${options[@]}" --batch --skip-column-names "$schema" \
                    --execute="SELECT (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE()) + (SELECT COUNT(*) FROM information_schema.routines WHERE routine_schema = DATABASE()) + (SELECT COUNT(*) FROM information_schema.events WHERE event_schema = DATABASE())"
                ;;
            dump)
                mariadb-dump "${options[@]}" --single-transaction --quick --hex-blob \
                    --routines --events --no-tablespaces --skip-add-drop-table "$schema"
                ;;
            import)
                mariadb "${options[@]}" --binary-mode "$schema"
                ;;
        esac
    ' state-db "$1" "$schema" 2>/dev/null; then
        fail "Database $1 failed. Check bundled database status and the configured application secret."
    fi
}

app() {
    "${compose[@]}" run --rm --no-deps --pull never -T --entrypoint sh app -euc "$1"
}

assert_app_stopped() {
    local running
    running=$("${compose[@]}" ps --status running --quiet app)
    [[ -z "$running" ]] || fail "Stop the application and all writers before proceeding."
}

case "${1:-}" in
    --help|-h) usage; exit 0 ;;
    verify)
        [[ $# == 2 ]] || { usage >&2; exit 2; }
        verify "$2"
        exit
        ;;
    backup)
        [[ $# == 4 ]] || { usage >&2; exit 2; }
        ;;
    restore)
        [[ $# == 5 && $5 == --confirm-empty-target ]] || { usage >&2; exit 2; }
        ;;
    *) usage >&2; exit 2 ;;
esac

mode=$1
project=$2
schema=$3
destination=$4
[[ "$project" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || fail "Invalid Compose project name."
[[ "$schema" =~ ^[a-zA-Z0-9_]+$ ]] || fail "Invalid database schema name."
[[ -f compose.yaml && -f compose.override.yaml ]] || fail "Run this command from the distribution checkout."
compose=(docker compose --project-name "$project" --file compose.yaml --file compose.override.yaml)
umask 077

if [[ "$mode" == backup ]]; then
    assert_app_stopped
    tables=$(database count)
    [[ "$tables" =~ ^[1-9][0-9]*$ ]] || fail "The source database is empty or unavailable."
    mkdir -m 700 -- "$destination"
    trap 'rm -f -- "$destination"/{database.sql,app.tar,source,SHA256SUMS}; rmdir -- "$destination"' EXIT
    database dump > "$destination/database.sql"
    app 'cd /opt/syspass/app
         test -s config/config.xml
         tar --exclude=config/syspass.log -cf - config backup' > "$destination/app.tar"
    printf '%s\n%s\n' "$project" "$schema" > "$destination/source"
    (cd -- "$destination" && sha256sum database.sql app.tar source > SHA256SUMS)
    verify "$destination"
    trap - EXIT
    printf 'Backup verified at %s\n' "$destination"
else
    verify "$destination"
    mapfile -t source < "$destination/source"
    [[ "${source[0]}" != "$project" ]] || fail "Restore requires a different Compose project."
    [[ "${source[1]}" == "$schema" ]] || fail "The target schema must match the source schema."
    assert_app_stopped
    tables=$(database count)
    [[ "$tables" == 0 ]] || fail "The target database schema must be empty."
    # Expand mount paths inside the application container.
    # shellcheck disable=SC2016
    app 'cd /opt/syspass/app
         for dir in config backup; do
             test -d "$dir"
             test -w "$dir"
             entry=$(find "$dir" -mindepth 1 ! \( -name .blank -type f \) -print -quit)
             test -z "$entry"
         done' || fail "Target config and backup mounts must be empty and writable."
    database import < "$destination/database.sql"
    app 'umask 077
         cd /opt/syspass/app
         tar --no-same-owner --no-same-permissions -xf -
         test -s config/config.xml' < "$destination/app.tar"
    printf '%s\n' "Restore imported. Start the isolated app and verify decryption and authentication."
fi
