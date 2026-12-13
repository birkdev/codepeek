#!/bin/zsh
# Builds CodePeek.app (host app + Quick Look extension) without an Xcode project.
#
#   ./build.sh            build into .build/
#   ./build.sh install    re-detect file types, build, copy to /Applications,
#                         register the extension, launch the app once (hidden)
#   ./build.sh types      re-detect file types only (a plain build does it too
#                         when Config/languages.txt or Config/archives.txt changed)
#   ./build.sh render <file> <out.png> [dark|light]   render a preview to an image
#   ./build.sh uninstall  remove the installed app
set -euo pipefail

NAME=CodePeek
BUNDLE_ID=net.contentnetwork.codepeek
VERSION=0.1.0
MIN_OS=14.0

ROOT=${0:A:h}
BUILD=$ROOT/.build
APP=$BUILD/$NAME.app
APPEX=$APP/Contents/PlugIns/${NAME}Preview.appex
INSTALLED=/Applications/$NAME.app
TARGET="$(uname -m)-apple-macos$MIN_OS"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
SWIFTC=(xcrun swiftc -O -swift-version 5 -target $TARGET)
# Core reads archives through the system libarchive; Sources/CArchive declares its API.
CORE=(-I Sources/CArchive Sources/Core/*.swift)

cd "$ROOT"

probe_types() {
  mkdir -p "$BUILD"
  if [[ ! -x $BUILD/probe-types || scripts/probe-types.swift -nt $BUILD/probe-types ]]; then
    $SWIFTC scripts/probe-types.swift -o "$BUILD/probe-types"
  fi
  "$BUILD/probe-types" $BUNDLE_ID Config/types.tsv Config/languages.txt Config/archives.txt
}

stage_resources() {
  rm -rf "$BUILD/resources"
  mkdir -p "$BUILD/resources"
  cp Resources/*.js Resources/*.LICENSE Config/languages.txt Config/filenames.txt Config/archives.txt "$BUILD/resources/"
}

build() {
  if [[ ! -f Config/types.tsv || Config/languages.txt -nt Config/types.tsv || Config/archives.txt -nt Config/types.tsv ]]; then
    probe_types
  fi
  stage_resources

  rm -rf "$APP"
  mkdir -p "$APP/Contents/MacOS" "$APPEX/Contents/MacOS" "$APPEX/Contents/Resources"
  python3 scripts/make-plists.py Config/types.tsv $NAME $BUNDLE_ID $VERSION $MIN_OS \
    "$APP/Contents/Info.plist" "$APPEX/Contents/Info.plist"
  cp "$BUILD"/resources/* "$APPEX/Contents/Resources/"

  $SWIFTC -module-name $NAME Sources/App/*.swift -o "$APP/Contents/MacOS/$NAME"
  # An app extension has no main(); the system's NSExtensionMain is the entry point.
  $SWIFTC -module-name ${NAME}Preview -parse-as-library -application-extension \
    -Xlinker -e -Xlinker _NSExtensionMain \
    $CORE Sources/Extension/*.swift -o "$APPEX/Contents/MacOS/${NAME}Preview"

  # Sign with a real identity when there is one (stable across rebuilds), else ad hoc.
  local identity=${SIGN_ID:-$(security find-identity -v -p codesigning 2>/dev/null | awk '/^ *1\)/ {print $2}')}
  identity=${identity:--}
  codesign --force --sign "$identity" --options runtime --timestamp=none \
    --entitlements Sources/Extension/Extension.entitlements "$APPEX"
  codesign --force --sign "$identity" --options runtime --timestamp=none "$APP"
  # Keep this copy out of the system's app and extension databases; only the installed one counts.
  $LSREGISTER -u "$APP" >/dev/null 2>&1 || true
  print "built $APP"
}

install() {
  # Which type macOS gives an extension shifts as apps are installed and removed,
  # so look again on every install and say so when something moved.
  local before=$(cat Config/types.tsv 2>/dev/null)
  probe_types
  if [[ -n $before && $before != "$(cat Config/types.tsv)" ]]; then
    print "file types changed since the last probe:"
    diff <(print -r -- "$before") Config/types.tsv | grep '^[<>]' | sed 's/^</  gone: /; s/^>/  new:  /' || true
  fi
  build
  rm -rf "$INSTALLED"
  ditto "$APP" "$INSTALLED"
  $LSREGISTER -f "$INSTALLED"
  pluginkit -a "$INSTALLED/Contents/PlugIns/${NAME}Preview.appex"
  pluginkit -e use -i $BUNDLE_ID.preview
  # macOS only gives an app's type declarations full standing once the app has been
  # launched. Do that here, hidden; with --register the app exits immediately.
  open -g -j "$INSTALLED" --args --register
  qlmanage -r >/dev/null 2>&1 || true
  print "installed $INSTALLED"
}

case ${1:-build} in
  build) build ;;
  install) install ;;
  types) probe_types ;;
  render)
    stage_resources
    $SWIFTC -parse-as-library $CORE Tools/render.swift -o "$BUILD/render"
    "$BUILD/render" "$BUILD/resources" "${@:2}"
    ;;
  uninstall)
    pluginkit -r "$INSTALLED/Contents/PlugIns/${NAME}Preview.appex" 2>/dev/null || true
    $LSREGISTER -u "$INSTALLED" >/dev/null 2>&1 || true
    rm -rf "$INSTALLED"
    print "removed $INSTALLED"
    ;;
  *) print -u2 "usage: ./build.sh [build|install|types|render <file> <out.png> [dark|light]|uninstall]"; exit 2 ;;
esac
