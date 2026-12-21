#!/bin/bash
#
# Prepares assets/pgnviewer.js (the PgnViewer bundle used by this theme
# component, loaded as a theme asset), building it from a git repository or a local
# checkout, or downloading a published release from npm.
#
# Usage:
#   ./prepare-pgnviewer.sh --git <url> [--ref <branch|tag|commit>]
#   ./prepare-pgnviewer.sh --path <dir> [--in-place]
#   ./prepare-pgnviewer.sh --npm [<version>]
#
# Examples:
#   ./prepare-pgnviewer.sh --git https://github.com/mliebelt/pgn-viewer.git --ref main
#   ./prepare-pgnviewer.sh --path ../pgn-viewer
#   ./prepare-pgnviewer.sh --npm 1.8.3
#
# Options:
#   --git <url>     clone the repository (any URL or path that `git clone` accepts)
#   --ref <ref>     branch, tag or commit to build (default: the remote's default branch)
#   --path <dir>    build the working tree of a local checkout, uncommitted changes included.
#                   The tree is copied to a temporary folder first, so <dir> is left untouched.
#   --in-place      with --path: build inside <dir> (reuses its node_modules, writes <dir>/lib)
#   --npm [<ver>]   download the published bundle from npm/jsdelivr (default: latest)
#   --keep          keep the temporary build folder
#   -h, --help      show this help
#
# Building needs git, Node 20.9 or later (18 works with a workaround) and npm,
# plus network access to the npm registry.
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# A theme asset, not a file under javascripts/: Discourse refuses theme JS
# files over 1 MiB (the bundle is bigger), while assets may be up to 8 MB.
DEST="$SCRIPT_DIR/assets/pgnviewer.js"
PKG="@mliebelt/pgn-viewer"

MODE=""
SRC=""
REF=""
IN_PLACE=0
KEEP=0
NPM_VERSION=""

usage() { sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; }
die() { echo "Error: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --git)      MODE=git;  SRC="${2:-}"; [ -n "$SRC" ] || die "--git needs a URL"; shift 2 ;;
    --ref)      REF="${2:-}"; [ -n "$REF" ] || die "--ref needs a value"; shift 2 ;;
    --path)     MODE=path; SRC="${2:-}"; [ -n "$SRC" ] || die "--path needs a folder"; shift 2 ;;
    --in-place) IN_PLACE=1; shift ;;
    --npm)      MODE=npm
                if [ -n "${2:-}" ] && [ "${2#-}" = "$2" ]; then NPM_VERSION="$2"; shift; fi
                shift ;;
    --keep)     KEEP=1; shift ;;
    -h|--help)  usage; exit 0 ;;
    *)          usage >&2; die "unknown argument: $1" ;;
  esac
done

[ -n "$MODE" ] || { usage >&2; die "choose one of --git, --path, --npm"; }
[ -z "$REF" ] || [ "$MODE" = git ] || die "--ref works only with --git"
[ "$IN_PLACE" = 0 ] || [ "$MODE" = path ] || die "--in-place works only with --path"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/pgnviewer.XXXXXX")"
cleanup() {
  if [ "$KEEP" = 1 ]; then echo "Build folder kept: $WORK"; else rm -rf "$WORK"; fi
}
trap cleanup EXIT

BUNDLE="$WORK/dist.js"
SOURCE_DESC=""

need() { command -v "$1" >/dev/null 2>&1 || die "'$1' is required"; }

# The pgn-viewer toolchain (webpack-cli 7) wants Node >= 20.9. Node 18 works
# too, if the Web Crypto API is made global (serialize-javascript needs it).
check_node() {
  local ver major
  ver="$(node -p 'process.versions.node')"
  major="${ver%%.*}"
  if [ "$major" -lt 18 ]; then
    die "Node $ver is too old: pgn-viewer needs Node 20.9 or later (18 works with a workaround)"
  elif [ "$major" -lt 19 ]; then
    echo "Warning: Node $ver is older than the 20.9 pgn-viewer asks for; enabling global Web Crypto as a workaround" >&2
    export NODE_OPTIONS="${NODE_OPTIONS:+$NODE_OPTIONS }--experimental-global-webcrypto"
  elif [ "$major" -lt 20 ]; then
    echo "Warning: Node $ver is older than the 20.9 pgn-viewer asks for; trying anyway" >&2
  fi
}

# Builds the bundle in folder $1 and copies it to $BUNDLE.
# Only webpack is run: the type declarations (npm run build) are not needed here.
build_tree() {
  local dir="$1"
  need node; need npm
  check_node
  [ -f "$dir/package.json" ] || die "$dir does not look like pgn-viewer (no package.json)"
  grep -q '"name": *"@mliebelt/pgn-viewer"' "$dir/package.json" \
    || echo "Warning: $dir/package.json is not @mliebelt/pgn-viewer, trying anyway" >&2
  (
    cd "$dir"
    if [ -d node_modules ] && [ "$IN_PLACE" = 1 ]; then
      echo "Using existing node_modules"
    elif [ -f package-lock.json ]; then
      echo "Installing dependencies (npm ci)..."
      npm ci --ignore-scripts --no-audit --no-fund --loglevel=error
    else
      echo "Installing dependencies (npm install)..."
      npm install --ignore-scripts --no-audit --no-fund --loglevel=error
    fi
    echo "Building bundle (webpack, production)..."
    npx --no-install webpack --config webpack.prod.cjs
  )
  [ -f "$dir/lib/dist.js" ] || die "build did not produce lib/dist.js"
  cp "$dir/lib/dist.js" "$BUNDLE"
}

case "$MODE" in
  git)
    need git
    echo "Cloning $SRC ..."
    if [ -n "$REF" ]; then
      # A branch or tag clones shallow; any other ref (a commit) needs the full history.
      if ! git clone -q --depth 1 --branch "$REF" "$SRC" "$WORK/src" 2>/dev/null; then
        rm -rf "$WORK/src"
        git clone -q "$SRC" "$WORK/src"
        git -C "$WORK/src" checkout -q "$REF"
      fi
    else
      git clone -q --depth 1 "$SRC" "$WORK/src"
    fi
    COMMIT="$(git -C "$WORK/src" rev-parse --short HEAD)"
    SOURCE_DESC="git $SRC ${REF:+($REF) }@ $COMMIT"
    build_tree "$WORK/src"
    ;;

  path)
    [ -d "$SRC" ] || die "folder not found: $SRC"
    SRC="$(cd "$SRC" && pwd)"
    DESC_REV=""
    if git -C "$SRC" rev-parse --git-dir >/dev/null 2>&1; then
      DESC_REV="$(git -C "$SRC" rev-parse --abbrev-ref HEAD) @ $(git -C "$SRC" rev-parse --short HEAD)"
      [ -z "$(git -C "$SRC" status --porcelain --untracked-files=no)" ] || DESC_REV="$DESC_REV +local changes"
    fi
    SOURCE_DESC="path $SRC${DESC_REV:+ ($DESC_REV)}"
    if [ "$IN_PLACE" = 1 ]; then
      build_tree "$SRC"
    else
      echo "Copying $SRC ..."
      mkdir -p "$WORK/src"
      tar -C "$SRC" --exclude=./node_modules --exclude=./.git --exclude=./lib -cf - . \
        | tar -C "$WORK/src" -xf -
      build_tree "$WORK/src"
    fi
    ;;

  npm)
    need curl
    if [ -z "$NPM_VERSION" ]; then
      echo "Resolving latest version..."
      NPM_VERSION=$(curl -fsS "https://registry.npmjs.org/${PKG}/latest" \
        | sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -1)
      [ -n "$NPM_VERSION" ] || die "could not resolve latest version"
    fi
    # The bundle name changed between versions (pgnv.js -> dist.js): ask jsdelivr.
    BUNDLE_PATH=$(curl -fsS "https://data.jsdelivr.com/v1/packages/npm/${PKG}@${NPM_VERSION}" \
      | sed -n 's/.*"default"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -1)
    [ -n "$BUNDLE_PATH" ] || die "could not determine bundle filename"
    BUNDLE_PATH="${BUNDLE_PATH#/}"
    URL="https://cdn.jsdelivr.net/npm/${PKG}@${NPM_VERSION}/${BUNDLE_PATH/.min.js/.js}"
    echo "Downloading $URL ..."
    if ! curl -fsS -o "$BUNDLE" "$URL"; then
      URL="https://cdn.jsdelivr.net/npm/${PKG}@${NPM_VERSION}/${BUNDLE_PATH}"
      echo "Retrying with $URL ..."
      curl -fsS -o "$BUNDLE" "$URL" || die "download failed"
    fi
    SOURCE_DESC="npm ${PKG}@${NPM_VERSION}"
    ;;
esac

SIZE=$(wc -c < "$BUNDLE")
echo "Bundle: $SIZE bytes"
[ "$SIZE" -ge 100000 ] || die "bundle too small ($SIZE bytes), probably not the full bundle"
[ "$SIZE" -le 8000000 ] || die "bundle too big ($SIZE bytes): Discourse theme assets are limited to 8 MB"

# Patches for Discourse: the bundle is loaded as an ES module (no `this`)
# and the default CSP forbids eval / new Function().
PATCHED=0
# 1) UMD wrapper: `this` is undefined in an ES module -> use self
#    (webpack 5 writes `}(this,(()=>` in older builds, `}(this,()=>` in newer ones)
if grep -q '\.PGNV=[A-Za-z_$]*()}(this,' "$BUNDLE"; then
  sed -i.bak 's#\(\.PGNV=[A-Za-z_$]*()}\)(this,#\1(self,#' "$BUNDLE"; PATCHED=$((PATCHED + 1))
fi
# 2) Browser check with new Function()
if grep -q 'new Function("try {return this===window' "$BUNDLE"; then
  sed -i.bak 's|new Function("try {return this===window;}catch(e){ return false;}")|function(){try{return typeof window!=="undefined"}catch(e){return false}}|g' "$BUNDLE"
  PATCHED=$((PATCHED + 1))
fi
# 3) Webpack globalThis polyfill
if grep -q 'new Function("return this")' "$BUNDLE"; then
  sed -i.bak 's#this||new Function("return this")()#this||globalThis#g' "$BUNDLE"; PATCHED=$((PATCHED + 1))
fi
rm -f "$BUNDLE.bak"
echo "Applied $PATCHED compatibility patch(es)"
if grep -q 'new Function(' "$BUNDLE"; then
  echo "Warning: the bundle still calls new Function(): it may need 'unsafe-eval' in the CSP" >&2
fi
grep -q '\.PGNV=[A-Za-z_$]*()}(self,' "$BUNDLE" || echo "Warning: UMD wrapper not patched, check the bundle loads in Discourse" >&2

# Record where the bundle comes from, and drop the source map link (no map is shipped).
{
  echo "/* PgnViewer bundle prepared by prepare-pgnviewer.sh on $(date -u +%Y-%m-%dT%H:%M:%SZ) from: $SOURCE_DESC */"
  sed '/^\/\/# sourceMappingURL=/d' "$BUNDLE"
} > "$BUNDLE.out"

mkdir -p "$(dirname "$DEST")"
mv "$BUNDLE.out" "$DEST"
echo "Updated $DEST"
echo "  source: $SOURCE_DESC"
