# Glass Bench

A stained glass design planner built in Godot 4. It follows the real copper foil process: design, glass, pattern, cut, grind, foil, solder, finish.

This first build covers the Design step only.

## Run it

1. Open Godot 4.3 or newer.
2. Import this folder (pick `project.godot`) and press F5.

## Controls

| Action | Input |
| --- | --- |
| Cutter (select), Line, Arc, Circle, Box | V, L, A, C, B |
| Back to the cutter | Esc |
| Add to selection | Shift or Ctrl click |
| Window select | Drag right on empty paper (blue box, takes shapes fully inside) |
| Crossing select | Drag left on empty paper (green dashed box, takes anything it touches) |
| Select all | Ctrl+A |
| Spline, Fillet | S, F |
| Trim (Shift+click extends), Mirror, Rotate, Array, Polar array, Offset | T, M, Q, R, P, O |
| More ways to draw or modify (Arc: 3-point, start-center-end, center-start-end; Circle: radius, diameter, 2-point, 3-point, tan-tan-radius; Box: corners, from center, rotated; Trim/Extend; Array: rectangular, polar, along a path; Fillet/Chamfer; Measure: distance, radius, angle, area) | Click the small + on a ribbon button, or right-click it, and pick one; the button then shows your pick |
| Command line (LINE, L, TRIM, ZOOM, THEME name...; Enter or Space runs, empty Enter repeats) | Ctrl+9 or the CMD button |
| Command history (opens above the one-row command line) | F2 or the small arrow at its left |
| Scale selection (base point, then a typed factor like 12/8 or a click: factor = inches from base; SCALE, SC) | K |
| Rescale whole drawing and panel size | RESCALE factor (command line) |
| Make a layer current (creates it if missing) | LAYER name, LA name |
| Cycle grid style (square, hex, polar) | G |
| Grid on/off | F7 or Shift+G |
| Grid snap, ortho, object snaps | F9, F8, F3 |
| Piece fill, origin and axes | F6, X |
| Minimize or restore the one-row ribbon (or the arrow at its right end) | Ctrl+0 |
| Keyboard overlay (dims and blurs the app; Esc, F1 or a click closes; Full list shows every control as text) | F1 or the keyboard icon at the top right |
| Settings (theme and custom color, grid, snaps, command line, clock) | Gear icon at the top right |
| Cycle theme | F10 (or the settings gear) |
| Zoom | Mouse wheel |
| Pan | Middle or right drag |
| Fit panel | Home |
| Undo, redo | Ctrl+Z, Ctrl+Y |
| Delete selection | Delete |
| New, open, save, save as, export (print pattern); also the icons at the top right | Ctrl+N, Ctrl+O, Ctrl+S, Ctrl+Shift+S, Ctrl+P |

Layers (side panel): each layer has a color, a weight (hairline, 1/8, 3/16, 7/32, 1/4, 3/8 in, drawn at that real width so foil-weight lines grow with zoom), a line type (solid, dashed, dotted, center), V (visible), L (locked) and Cut toggles. Only visible Cut layers form glass pieces; turn Cut off for reference or construction lines. New shapes go on the current layer; "Move here" reassigns the selection. Projects save as format 2; format 1 files still open (all shapes land on layer 0).

Draw tools stay active until Esc, like CAD. Lines chain from the last point; right-click ends a chain. Arcs take three clicks: start, end, then a point the arc passes through.

The glass cutter is the default pointer. Hovering a shape outlines it. Click to select, drag to move, and drag the white handles to reshape (line ends, box corners, circle center and radius, arc start, end and middle).

Snaps, each toggleable in the side panel: end, mid, center, intersection, tangent (while drawing a line) and grid. Object snaps win over the grid.

Projects save as `.glassbench` JSON files. Units are inches, with the origin at the panel's bottom-left corner.

Photo trace: Home > View > Insert photo (or the commands PHOTO, TRACE, IMAGEATTACH) picks a PNG, JPG or WEBP and shows it under the grid and shapes at 45% opacity, fitted to the panel. The Photo trace card in the side panel has opacity, grayscale, lock, show/hide (H), rotation, Move photo (drag; corners scale, the round handle rotates), Calibrate (click two points on the photo, type the real distance, math allowed, e.g. 3/2*2) and Remove. The photo is a visual aid only: snapping, picking, pieces and exports ignore it. Projects save as format 4: the photo is stored as its file path (absolute) plus position, scale, rotation, opacity and flags, not embedded. If the file is gone on open, the status bar warns, the position is kept, and Insert photo relinks it (a file with the same name next to the project file is found automatically). Formats 1 to 3 still open.

## Layout

- `scripts/design_canvas.gd`: drawing surface, grid, snapping, tools
- `scripts/geometry.gd`: geometry helpers
- `scripts/project_data.gd`: project model and save format
- `scripts/glass_library.gd` and `data/glass_library.json`: 32 starter sheets from Delphi Glass listings (prices and colors approximate)
- `tests/run_tests.gd`: headless tests

## Tests

```
godot --headless --path . --script res://tests/run_tests.gd
```

Also `test_trim.gd`, `test_transform.gd`, `test_pieces.gd` and `test_modify_tools.gd` in `tests/`.

## Next

Fillet and spline; then the Glass step (assign sheets to detected pieces) and the Pattern step (numbered pieces, 1:1 Letter or Ledger print).

The ribbon is one compact row of icon buttons (hover for name and hotkey) under a header that holds the title, the steps, the file icons, the keyboard (F1) icon and the settings gear. The canvas takes all the height below. The command line and the status toggles float over its bottom edge as translucent overlays (mouse input passes through to the drawing except on their buttons): bottom left, a one-row command line (prompt, typed text, then the last result or a hint; F2 opens up to 8 lines of history above it); bottom right, the cursor X Y (L and angle while drawing), GRID, SNAP, ORTHO, OSNAP, AXES, HUD, FILL and CMD toggles, the current layer and the clock. With the command line off, status messages show small at the top left of the canvas. The older customizable ribbon (Customize dialog, docking, pinning) is archived in `scripts/ui/ribbon.gd` behind `ENABLE_CUSTOMIZE`.

Font: Space Grotesk, SIL Open Font License (see `assets/fonts/OFL.txt`).
