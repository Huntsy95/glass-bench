# Glass Bench

Glass Bench is a stained glass design planner built in Godot 4.3. It follows the copper foil process step by step: design, glass, pattern, layout, cut, grind, foil, solder and finish. You draw a panel in inches, the app finds the glass pieces, and you take it from there to a printed pattern, a buying plan and a hanging setup.

## Run it

1. Install Godot 4.3.
2. Open the Godot project manager, import this folder (pick `project.godot`) and open it.
3. Press F5.

For Windows exports and the CI build, see [BUILDING.md](BUILDING.md).

## What works today

**Design.** Draw with line, arc, circle, box and spline, each with variants in the ribbon's + menu. Edit with trim, extend, mirror, rotate, scale, offset, rectangular, polar and path arrays, fillet and chamfer. Type exact points and distances with math (`@12*2<45`, `3/8`). Snap to ends, midpoints, centers, intersections, tangents and the grid, with ortho and square, hex or polar grids. Layers carry a color, a foil weight, a line type and a Cut flag. Measure distance, radius, angle and area. Insert a photo, calibrate it against a known distance and trace over it. Closed outlines become numbered pieces.

**Glass.** Assign glass from the built-in library of 32 starter sheets to any piece.

**Pattern.** Export a 1:1 pattern as SVG, or as a PDF tiled over Letter or Ledger pages with crop marks, alignment crosses, piece numbers, optional glass names and a 1 inch calibration square.

**Layout.** Place pieces on store-size sheets with the grain along the sheet. Designer mode lays them out automatically. Artisan mode lets you drag them. Offcuts from earlier cuts can be reused.

**Cut (Artisan).** Score and break each piece in a minigame, with grades and job accolades.

**Finish.** Design the hanging hardware: frame, hooks, chain or beads, or a stand, with weight and rating estimates.

The cut safety checker marks hard cuts on the canvas (tight curves, notches, thin necks, long thin pieces, tiny pieces, weak joints). Toggle it with `SAFETY`. Brand names shown in the UI follow a parody rule: the first letter becomes a B, so Delphi Glass shows as Belphi Blass.

Grind, Foil and Solder are placeholders for now.

## Modes

The pill beside the title switches between two modes. **Designer** covers planning and buying: steps 1 to 4 plus Finish. **Artisan** opens the bench steps (Cut and on) and gives manual control of layout. The mode is remembered between runs.

## Tests

```
godot --headless --path . --script res://tests/run_tests.gd
```

That runs the core suite. Every file in `tests/` is its own suite, and each prints `All tests passed.` when it is clean. BUILDING.md has a loop that runs them all.

## Docs

The [user guide](docs/USER_GUIDE.md) covers the workspace, every tool, typed input, the hotkeys and the command aliases. In the app, F1 opens a keyboard overlay with a full list.

Font: Space Grotesk, SIL Open Font License (see `assets/fonts/OFL.txt`).
