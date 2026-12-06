#!/usr/bin/env bash
# Copyright 2026 Rubén Domínguez. SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=upstream.env
source "$root/upstream.env"
destination=${1:?Specify the destination for the pinned upstream source.}
shift

repo=${UPSTREAM_REPO:-}
if [[ -z "$repo" ]]; then
    repo=$(mktemp -d)
    trap 'rm -rf -- "$repo"' EXIT
    git init -q "$repo"
    git -C "$repo" fetch --no-tags --depth=1 https://github.com/nuxsmin/sysPass.git "$UPSTREAM_REVISION"
fi

mkdir -- "$destination"
git -C "$repo" archive "$UPSTREAM_REVISION" -- "$@" | tar -xf - -C "$destination"
