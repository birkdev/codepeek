#!/bin/zsh
# Rebuilds Resources/highlight.bundle.js from the official highlight.js CDN build:
# the core plus every language grammar, concatenated into one file, followed by
# the one third-party grammar (Zig). Grammars written for this project live in
# Resources/grammars.js and are not touched by this script.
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

# Zig is not in highlight.js; this is the grammar its organisation lists for it.
# It predates the current scope names, so two are renamed to ones themes know:
# without that, numbers and function names come out uncoloured.
ZIG_VERSION=1.0.2
mkdir zig && cd zig
npm pack "highlightjs-zig@$ZIG_VERSION" --silent >/dev/null
tar -xzf ./*.tgz
printf '\n' >> "$OUT"
sed -e 's/className:"numbers"/className:"number"/' \
    -e 's/className:"function"/className:"title.function"/' package/dist/zig.min.js >> "$OUT"
cp package/LICENSE "$ROOT/Resources/highlightjs-zig.LICENSE"
cd ..
print "highlight.js $(grep -m1 '"version"' package/package.json | tr -dc '0-9.') + zig $ZIG_VERSION -> ${OUT:t} ($(wc -c < "$OUT" | tr -d ' ') bytes)"
