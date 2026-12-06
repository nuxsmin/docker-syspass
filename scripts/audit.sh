#!/usr/bin/env bash
# Copyright 2026 Rubén Domínguez. SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=upstream.env
source upstream.env

scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
./scripts/extract-upstream.sh "$scratch/source" composer.json composer.lock
printf 'Auditing production dependencies locked at upstream revision %s.\n' "$UPSTREAM_REVISION"
docker run --rm --mount "type=bind,src=$scratch/source,dst=/app,readonly" \
    --workdir /app "$COMPOSER_IMAGE" --no-plugins --no-scripts audit --locked --no-dev
