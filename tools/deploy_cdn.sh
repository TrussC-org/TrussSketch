#!/usr/bin/env bash
#
# deploy_cdn.sh — publish the TrussSketch engine + embed loader to the R2 CDN.
#
#   ./tools/deploy_cdn.sh <version>     # e.g. 0.6.5  -> a pinned, immutable release
#   ./tools/deploy_cdn.sh latest        # the unstable dev/testing alias
#
# Uploads to the `trussc-sketch-cdn` bucket ROOT (served as cdn.trussc.org):
#
#   cdn.trussc.org/<version>/TrussSketch.js|.wasm|.data   <- the engine
#   cdn.trussc.org/sketch@<version>.js                    <- the embed loader
#
# The loader is version-stamped on upload (its __TRUSSKETCH_VERSION__ placeholder
# is replaced with <version> so its default cdnBase points back at this release).
#
# Uploads use the aws CLI with an R2 API token ("Object Read & Write", limited
# to this bucket). A bucket-scoped token works only through the S3-compatible
# API, not through wrangler. The key file (R2_ENV_FILE to override) holds:
#
#   AWS_ACCESS_KEY_ID=...
#   AWS_SECRET_ACCESS_KEY=...
#   AWS_DEFAULT_REGION=auto
#   R2_ENDPOINT=https://<account id>.r2.cloudflarestorage.com
#
set -euo pipefail

VERSION="${1:?usage: deploy_cdn.sh <version>|latest}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BIN_DIR="$ROOT_DIR/bin"
LOADER="$ROOT_DIR/web/trussketch-loader.js"
BUCKET="trussc-sketch-cdn"
R2_ENV_FILE="${R2_ENV_FILE:-$HOME/.config/trussc.org/cf-r2}"

# --- preflight: refuse to run without built artifacts / loader ---------------
missing=0
for f in TrussSketch.js TrussSketch.wasm TrussSketch.data; do
    if [[ ! -f "$BIN_DIR/$f" ]]; then
        echo "error: missing engine artifact $BIN_DIR/$f — build the engine first" >&2
        missing=1
    fi
done
if [[ ! -f "$LOADER" ]]; then
    echo "error: missing loader $LOADER" >&2
    missing=1
fi
if [[ ! -r "$R2_ENV_FILE" ]]; then
    echo "error: R2 key file not found: $R2_ENV_FILE (see docs/CDN.md)" >&2
    missing=1
fi
if ! command -v aws >/dev/null; then
    echo "error: aws CLI not found; uploads to R2 use 'aws s3 cp'" >&2
    missing=1
fi
[[ "$missing" -eq 0 ]] || exit 1

# r2_put <key> <file> <content-type>
# The key file is read in a subshell so the credentials stay out of this shell.
r2_put() {
    local key="$1" file="$2" content_type="$3"
    (
        set -a
        # shellcheck disable=SC1090
        source "$R2_ENV_FILE"
        set +a
        # aws CLI 2.23+ adds CRC checksums by default; send them only when required.
        export AWS_REQUEST_CHECKSUM_CALCULATION=when_required
        export AWS_RESPONSE_CHECKSUM_VALIDATION=when_required
        aws s3 cp "$file" "s3://$BUCKET/$key" \
            --endpoint-url "$R2_ENDPOINT" \
            --content-type "$content_type" \
            --cache-control "$CACHE" \
            --only-show-errors
    )
}

# --- stamp the loader with this version --------------------------------------
STAMPED="$(mktemp)"
trap 'rm -f "$STAMPED"' EXIT
sed "s/__TRUSSKETCH_VERSION__/${VERSION}/g" "$LOADER" > "$STAMPED"

# --- cache policy -------------------------------------------------------------
# Pinned releases never change once uploaded -> browsers may cache them forever.
# 'latest' is a mutable alias -> keep its TTL short so updates propagate.
if [[ "$VERSION" == "latest" ]]; then
    CACHE="public, max-age=300"
else
    CACHE="public, max-age=31536000, immutable"
fi

echo "Deploying TrussSketch '$VERSION' to R2 bucket '$BUCKET'..."
echo

# --- engine artifacts --------------------------------------------------------
# Explicit content-types: Cloudflare only brotli-compresses known compressible
# types, and type sniffing gets these wrong (.js missing, .data as png).
r2_put "${VERSION}/TrussSketch.js"   "$BIN_DIR/TrussSketch.js"   "application/javascript"
r2_put "${VERSION}/TrussSketch.wasm" "$BIN_DIR/TrussSketch.wasm" "application/wasm"
r2_put "${VERSION}/TrussSketch.data" "$BIN_DIR/TrussSketch.data" "application/octet-stream"

# --- version-stamped embed loader --------------------------------------------
r2_put "sketch@${VERSION}.js"        "$STAMPED"                  "application/javascript"

echo
echo "Done. Uploaded:"
echo "  engine  -> $BUCKET/${VERSION}/TrussSketch.js"
echo "          -> $BUCKET/${VERSION}/TrussSketch.wasm"
echo "          -> $BUCKET/${VERSION}/TrussSketch.data"
echo "  loader  -> $BUCKET/sketch@${VERSION}.js  (stamped VERSION=${VERSION})"
echo
echo "Embed URL: https://cdn.trussc.org/sketch@${VERSION}.js"
if [[ "$VERSION" == "latest" ]]; then
    echo "NOTE: 'latest' is the unstable alias — do not use it in production embeds."
fi
