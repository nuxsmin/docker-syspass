#!/usr/bin/env bash
set -euo pipefail
sh -n docker/entrypoint.sh
bash -n upstream.env
for script in scripts/*.sh tests/*.sh; do
    bash -n "$script"
done
if command -v shellcheck >/dev/null; then
    shellcheck -x docker/entrypoint.sh scripts/*.sh tests/*.sh
else
    echo 'ShellCheck unavailable; shell syntax checked with sh/bash.'
fi
if command -v hadolint >/dev/null; then
    hadolint --ignore DL3008 Dockerfile
else
    echo 'Hadolint unavailable.'
fi
git diff --check
