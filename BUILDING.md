# Building Glass Bench

Godot 4.3 (stable) is required.

## Run from the editor
Open the folder in Godot 4.3 and press F5.

## Renderer
`project.godot` uses the default Forward+ renderer. The app's shaders also work on
GL Compatibility (see the note in `scripts/ui/blur_backdrop.gdshader`); if a Windows
machine has an old GPU, switch `rendering/renderer/rendering_method` to
`gl_compatibility` for the widest support.

## Export the Windows .exe locally
1. Editor > Manage Export Templates > Download (or install the 4.3 `.tpz`).
2. Project > Export > "Windows Desktop" > Export Project to `export/GlassBench.exe`
   (the PCK is embedded, so it is a single file; tests and `*.md` are excluded).

Headless: `godot --headless --path . --export-release "Windows Desktop" export/GlassBench.exe`

## CI artifact
`.github/workflows/build-windows.yml` runs on push to `main` (or manually from the
Actions tab). It runs all tests, exports, and uploads `GlassBench-windows.zip`
as the `GlassBench-windows` artifact on the workflow run page.

## Tests
```
for t in tests/*.gd; do godot --headless --path . --script res://$t | tail -1; done
```
Each suite must print `All tests passed.`

Note: on Linux/CI the exe icon/version resources are not applied (rcedit needs Wine);
export prints a harmless warning. Export from the Windows editor to get the icon embedded.
