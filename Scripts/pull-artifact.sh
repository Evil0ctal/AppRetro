#!/usr/bin/env bash
# Download the latest successful `build-tipa` workflow artifact from GitHub
# Actions into ./build/.
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v gh >/dev/null 2>&1; then
    echo "gh (GitHub CLI) not found. See https://cli.github.com/" >&2
    exit 1
fi

WORKFLOW="build-tipa.yml"
BRANCH="${1:-main}"
OUT=build

echo "==> Finding latest successful run of $WORKFLOW on $BRANCH"
RUN_ID=$(gh run list \
    --workflow "$WORKFLOW" \
    --branch "$BRANCH" \
    --status success \
    --limit 1 \
    --json databaseId \
    --jq '.[0].databaseId')

if [ -z "$RUN_ID" ] || [ "$RUN_ID" = "null" ]; then
    echo "No successful run found. List recent runs:" >&2
    gh run list --workflow "$WORKFLOW" --limit 5
    exit 1
fi

echo "==> Run #$RUN_ID — downloading artifact"
mkdir -p "$OUT"
# `gh run download` creates $OUT/<artifact-name>/... — keep it predictable
# by downloading into a scratch dir then moving .tipa and sums up one level.
STAGE=$(mktemp -d)
gh run download "$RUN_ID" --dir "$STAGE"

find "$STAGE" -name "*.tipa" -exec cp {} "$OUT"/ \;
find "$STAGE" -name "SHA256SUMS.txt" -exec cp {} "$OUT"/ \;
rm -rf "$STAGE"

echo "==> Done. Contents of $OUT/:"
ls -lh "$OUT"/
