#!/usr/bin/env bash
# Copyright 2026 Rubén Domínguez. SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

artifacts=${1:?Specify the downloaded artifact directory.}
layout=${2:?Specify a new OCI layout directory.}
mkdir -- "$layout"

for arch in amd64 arm64; do
    candidate="$artifacts/syspass-linux-$arch"
    (cd "$candidate" && sha256sum --check syspass.tar.sha256)
    tar -xf "$candidate/syspass.tar" -C "$layout"
    # The layout index points to the candidate image index, which holds the attestations.
    digest=$(jq -er '
        .manifests | select(length == 1) | .[0] |
        select(.mediaType == "application/vnd.oci.image.index.v1+json") |
        .digest | select(test("^sha256:[a-f0-9]{64}$"))
    ' "$layout/index.json")
    cp -- "$layout/blobs/sha256/${digest#sha256:}" "$layout/$arch.json"
    if ! jq -e --arg arch "$arch" '
        .mediaType == "application/vnd.oci.image.index.v1+json" and
        ([.manifests[] | select(.platform.os == "linux")] as $images |
            ($images | length) == 1 and $images[0].platform.architecture == $arch and
            all(.manifests[] | select(.digest != $images[0].digest);
                .annotations["vnd.docker.reference.type"] == "attestation-manifest" and
                .annotations["vnd.docker.reference.digest"] == $images[0].digest) and
            (.manifests | length) > 1)
    ' "$layout/$arch.json" >/dev/null; then
        echo "Expected a linux/$arch candidate index with associated attestations." >&2
        exit 1
    fi
done

jq -s '{
    schemaVersion: 2,
    mediaType: "application/vnd.oci.image.index.v1+json",
    manifests: [.[].manifests[]]
}' "$layout/amd64.json" "$layout/arm64.json" > "$layout/release.json"

checksum=$(sha256sum "$layout/release.json")
digest=${checksum%% *}
size=$(wc -c < "$layout/release.json")
mv -- "$layout/release.json" "$layout/blobs/sha256/$digest"
jq -n --arg digest "sha256:$digest" --argjson size "$size" '{
    schemaVersion: 2,
    manifests: [{mediaType: "application/vnd.oci.image.index.v1+json", digest: $digest, size: $size}]
}' > "$layout/index.json"
rm -- "$layout/amd64.json" "$layout/arm64.json"
