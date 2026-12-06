#!/usr/bin/env python3
"""Check repository-local Markdown links and references to Make targets."""

import json
import re
import subprocess
from pathlib import Path
from urllib.parse import unquote, urlsplit

root = Path(__file__).resolve().parents[1]
files = subprocess.check_output(
    ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
    cwd=root,
).decode().split("\0")
targets = set(re.findall(r"^([a-z][\w-]*):", (root / "Makefile").read_text(), re.M))
errors = []
for name in files:
    path = root / name
    if path.suffix.lower() != ".md" or not path.is_file():
        continue
    body = path.read_text()
    for link in re.findall(r"\]\(([^\s)]+)\)", body):
        part = urlsplit(link.strip("<>"))
        if part.scheme or part.netloc or not part.path:
            continue
        if not (path.parent / unquote(part.path)).exists():
            errors.append(f"{name}: missing link target {link}")
    for command in re.findall(r"^make ([\w-]+)(?:\s|$)", body, re.M):
        if command not in targets:
            errors.append(f"{name}: unknown Make target {command}")
coverage = (root / "docs" / "coverage.yaml").read_text().split("\n", 1)[1]
case_ids = set()
for case in json.loads(coverage):
    case_id = case["id"]
    if case_id in case_ids:
        errors.append(f"Duplicate coverage ID {case_id}")
    case_ids.add(case_id)
    if case["status"] not in {"passed", "failed", "blocked", "not_run", "not_applicable"}:
        errors.append(f"{case_id}: invalid coverage status")
    if not (root / case["evidence"]).is_file():
        errors.append(f"{case_id}: missing evidence file {case['evidence']}")
if errors:
    raise SystemExit("\n".join(errors))
print("Local Markdown paths, standalone Make commands and coverage evidence resolved.")
