#!/usr/bin/env bash
# Run from the repository root. Stdout carries only the acceptance summary.
set -euo pipefail
revision=unknown
trap 'rc=$?; if [ "$rc" -ne 0 ]; then printf "{\"ok\":false,\"revision\":\"%s\"}\\n" "$revision"; fi' EXIT
revision=$(git rev-parse HEAD)
if [ -n "$(git status --porcelain -- Sources Package.swift Verification/Operating)" ]; then
    revision="$revision-dirty"
fi
mkdir -p .build
for config in debug release; do
    swift run --package-path Verification/Operating --build-system native -c "$config" Operating > ".build/operating-$config.jsonl"
done
cmp .build/operating-debug.jsonl .build/operating-release.jsonl >&2
python3 Verification/Operating/oracle.py "$revision" < .build/operating-debug.jsonl
