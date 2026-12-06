#!/usr/bin/env bash
# Copyright 2026 Rubén Domínguez. SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=upstream.env
source upstream.env

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
./scripts/extract-upstream.sh "$work/source"
version_source="$work/source/lib/SP/Domain/Common/Providers/Version.php"
actual_version=$(sed -nE 's/.*const VERSION += \[([0-9]+), ([0-9]+), ([0-9]+)\];/\1.\2.\3/p' "$version_source")
actual_build=$(sed -nE 's/.*const BUILD += ([0-9]+);/\1/p' "$version_source")
if [[ "$actual_version" != "$APPLICATION_VERSION" || "$actual_build" != "$APPLICATION_BUILD" ]]; then
    echo 'The upstream version provider does not match upstream.env.' >&2
    exit 1
fi

revision=$(git rev-parse HEAD)
if [[ -n $(git status --porcelain --untracked-files=normal) ]]; then
    revision="$revision-dirty"
fi
args=(--load)
if [[ -n ${OCI_OUTPUT:-} ]]; then
    args=(--output "type=oci,dest=$OCI_OUTPUT" --attest type=sbom --attest 'type=provenance,mode=min')
fi
docker buildx build "${args[@]}" --pull --build-context "syspass=$work/source" \
    --tag "${SYSPASS_IMAGE:-syspass-local:dev}" \
    --build-arg "PHP_IMAGE=$PHP_IMAGE" --build-arg "NODE_IMAGE=$NODE_IMAGE" \
    --build-arg "COMPOSER_IMAGE=$COMPOSER_IMAGE" \
    --build-arg "UPSTREAM_REVISION=$UPSTREAM_REVISION" \
    --build-arg "APPLICATION_VERSION=$APPLICATION_VERSION" \
    --build-arg "APPLICATION_BUILD=$APPLICATION_BUILD" \
    --build-arg "DISTRIBUTION_REVISION=$revision" \
    --build-arg "BUILD_CREATED=$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    "$@" .
