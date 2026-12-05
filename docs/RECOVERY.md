# Verification and recovery

The standalone repository begins at the Thistlebrook import `b3ca456`. Development is on `feature/independent-world-v010`. Review the [compatibility matrix](COMPATIBILITY.md) and [release notes](RELEASE-NOTES.md) before approving a release.

## Reproduce from a fresh checkout

```sh
godot=$(bash scripts/setup-godot.sh all)
"$godot" --headless --path . --editor --import --quit
"$godot" --headless --path . --script res://tests/smoke.gd
python3 tests/protocol.py --godot "$godot"
python3 tests/live.py --godot "$godot" --binary /path/to/unchanged-familiar --profile artwork
GODOT_BIN="$godot" bash scripts/export-native.sh
GODOT_BIN="$godot" bash scripts/export-web.sh
python3 -m pip install playwright Pillow
python3 tests/web.py --chromium /path/to/chromium --output build/verification/screenshots
```

Use the `artwork` fixture with v0.4.14. The workflow supplies exact source commits and suitable profiles for earlier tags. `tests/live.py` creates a disposable runtime in a temporary directory. It seeds furnishings while that fixture is stopped and never opens a real household’s save. For graphical native sample captures, use `godot --path . -- --capture=/absolute/path/to/output`.

## CI artifacts

The public GitHub workflow uses standard Ubuntu x64 and Windows x64 runners. It cancels superseded PR runs and caches the pinned Godot editor and selected official templates. Download the exports and `SHA256SUMS` from **world-v0.1.0-exports**. **world-v0.1.0-verification** contains fixture logs. **world-v0.1.0-browser-screenshots** contains captures of the browser village, avatar and furnished cottage. **world-v0.1.0-windows-launch** captures the native launch once that job finishes. These workflow artifacts expire after 30 days.

## Vercel sample configuration

Use the repository root with its `vercel.json`. It builds the single-threaded Web preset into `build/web`, serves WASM with the correct MIME type and constrains network requests to the deployed origin. The local Chromium verification serves the same policy with Python’s static server. A Vercel deployment itself requires separate approval. The source and packages contain synthetic scenes and no household credentials.
