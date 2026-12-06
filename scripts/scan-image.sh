#!/usr/bin/env bash
# Copyright 2026 Rubén Domínguez. SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
umask 077

image=${1:?Specify a locally built image.}
report=${2:?Specify a destination for the sanitized JSON report.}
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
image_id=$(docker image inspect --format '{{.Id}}' "$image")
docker image save --output "$scratch/image.tar" "$image_id"
docker run --rm --mount "type=bind,src=$scratch/image.tar,dst=/image.tar,readonly" \
    aquasec/trivy:0.66.0 image --input /image.tar --scanners vuln,secret --format json > "$scratch/scan.json"

# Persist vulnerability fields and secret counts only. Raw secret matches stay private.
python3 - "$scratch/scan.json" "$image_id" "$report" <<'PY'
import collections
import json
import pathlib
import sys

report, image_id, output = sys.argv[1:]
scan = json.loads(pathlib.Path(report).read_text())
fields = ("VulnerabilityID", "PkgName", "InstalledVersion", "FixedVersion", "Severity")
findings = []
secret_matches = 0
for result in scan.get("Results", []):
    secret_matches += len(result.get("Secrets") or [])
    for finding in result.get("Vulnerabilities") or []:
        findings.append({field: finding.get(field) for field in fields})
counts = collections.Counter(finding["Severity"] for finding in findings)
gated = counts["CRITICAL"] + counts["HIGH"]
evidence = {
    "scanner": "Trivy 0.66.0",
    "image_id": image_id,
    "vulnerability_counts": dict(counts),
    "secret_matches": secret_matches,
    "gate_exit_code": int(bool(gated or secret_matches)),
    "findings": findings,
}
pathlib.Path(output).write_text(json.dumps(evidence, indent=2) + "\n")
print(f"Trivy found {gated} HIGH or CRITICAL vulnerabilities and {secret_matches} secret matches.")
sys.exit(evidence["gate_exit_code"])
PY
