# TrussSketch CDN Configuration

## Overview

TrussSketch is available via CDN for easy embedding in any website.

```html
<script src="https://cdn.trussc.org/sketch.js"></script>
<script type="text/tcs">
void draw() {
    clear(0.1f);
    drawCircle(getMouseX(), getMouseY(), 50);
}
</script>
```

## CDN Structure

- **Domain**: `cdn.trussc.org`
- **R2 Bucket**: `trussc-sketch-cdn`
- **Files**:
  - `sketch.js` - Loader script (users include this)
  - `TrussSketch.js` - Emscripten-generated JS
  - `TrussSketch.wasm` - WebAssembly binary (~2.8MB)

## Versioning

- `sketch.js` contains `VERSION` constant (e.g., `'1'`)
- WASM files are loaded with `?v=1` query param for cache busting
- When updating WASM, bump VERSION in sketch.js and re-upload all files

## CORS Configuration

```json
{
  "rules": [
    {
      "allowed": {
        "origins": ["*"],
        "methods": ["GET", "HEAD"],
        "headers": ["*"]
      },
      "maxAgeSeconds": 86400
    }
  ]
}
```

## Deploy Commands

```bash
./tools/deploy_cdn.sh 0.7.4     # a pinned release
./tools/deploy_cdn.sh latest    # the unstable alias
```

The script uploads with the aws CLI and an R2 API token, not with a wrangler login.
Create the token in the Cloudflare dashboard (R2 → Manage API Tokens) with
**Object Read & Write**, applied to the `trussc-sketch-cdn` bucket only. A
bucket-scoped token works only through the S3-compatible API.

Put the key in `~/.config/trussc.org/cf-r2` (`chmod 600`; set `R2_ENV_FILE` for another path):

```
AWS_ACCESS_KEY_ID=<Access Key ID>
AWS_SECRET_ACCESS_KEY=<Secret Access Key>
AWS_DEFAULT_REGION=auto
R2_ENDPOINT=https://<account id>.r2.cloudflarestorage.com
```

CORS is a bucket setting, which this key cannot change. Edit it in the dashboard
(R2 → bucket → Settings → CORS Policy), or log in to wrangler for that one command:

```bash
wrangler r2 bucket cors set trussc-sketch-cdn --file cors.json --force
```

## Local Development

When `sketch.js` is loaded from a local path (not cdn.trussc.org), it automatically uses local files:

```
mysite/
  sketch.js
  TrussSketch.js
  TrussSketch.wasm
  index.html
```

## For Users Who Want Fixed Versions

Download all three files and host locally:

1. Download from `cdn.trussc.org/sketch.js`, `TrussSketch.js`, `TrussSketch.wasm`
2. Place in your project
3. Reference local `sketch.js`

## Related

- Test site: `testSketchSite/` (example LP with background animation)
- Main editor: `trussc.org/sketch/`
