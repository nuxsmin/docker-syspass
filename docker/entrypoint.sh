#!/bin/sh
# Copyright 2026 Rubén Domínguez. SPDX-License-Identifier: GPL-3.0-or-later
set -eu
umask 077

if [ "${1:-}" = apache2-foreground ]; then
    case "${SYSPASS_HTTPS_ONLY:-0}" in
        0|1) ;;
        *) printf '%s\n' 'sysPass: SYSPASS_HTTPS_ONLY must be 0 or 1.' >&2; exit 1 ;;
    esac
    for directory in app/config app/backup app/cache app/temp /tmp; do
        if [ ! -d "$directory" ] || [ ! -w "$directory" ] || [ ! -x "$directory" ]; then
            printf 'sysPass: writable directory required: %s\n' "$directory" >&2
            exit 1
        fi
    done
    mkdir -p "$APACHE_RUN_DIR"
fi

exec "$@"
