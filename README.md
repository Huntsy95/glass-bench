# Glass Bench

A stained glass design planner built in Godot 4. It follows the real copper foil process: design, glass, pattern, cut, grind, foil, solder, finish.

This first build covers the Design step only.

## Run it

1. Open Godot 4.3 or newer.
2. Import this folder (pick `project.godot`) and press F5.

## Controls

| Action | Input |
| --- | --- |
| Select, Line, Arc, Circle, Box | V, L, A, C, B |
| Cycle grid (square, hex, polar, off) | G |
| Hide grid | Shift+G |
| Toggle origin and axes | X |
| Zoom | Mouse wheel |
| Pan | Middle or right drag |
| Fit panel | Home |
| Undo, redo | Ctrl+Z, Ctrl+Y |
| Cancel, delete | Esc, Delete |
| Save, open | Ctrl+S, Ctrl+O |

Lines chain from the last point until you press Esc or right-click. Arcs take three clicks: start, end, then a point the arc passes through. Snapping prefers line ends, corners and centers over the grid.

Projects save as `.glassbench` JSON files. Units are inches, with the origin at the panel's bottom-left corner.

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

## Next

Trim, mirror, array, polar array, offset and fillet tools; piece detection from closed shapes; then the Glass and Pattern steps.

Font: Pixelify Sans, SIL Open Font License (see `assets/fonts/OFL.txt`).
