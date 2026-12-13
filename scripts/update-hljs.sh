#!/bin/zsh
# Rebuilds Resources/highlight.bundle.js from the official highlight.js CDN build:
# the core plus every language grammar, concatenated into one file.
set -euo pipefail
ROOT=${0:A:h:h}
VERSION=${1:-latest}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

cd "$TMP"
npm pack "@highlightjs/cdn-assets@$VERSION" --silent >/dev/null
tar -xzf ./*.tgz

OUT="$ROOT/Resources/highlight.bundle.js"
cat package/highlight.min.js > "$OUT"
for f in package/languages/*.min.js; do
  printf '\n' >> "$OUT"
  cat "$f" >> "$OUT"
done
cp package/LICENSE "$ROOT/Resources/highlight.LICENSE"
print "highlight.js $(grep -m1 '"version"' package/package.json | tr -dc '0-9.') -> ${OUT:t} ($(wc -c < "$OUT" | tr -d ' ') bytes)"
