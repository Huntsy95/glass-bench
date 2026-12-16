# Glass Bench user guide

This guide walks through the app in the order you will use it. Hotkeys and command aliases are listed in tables near the end. Press F1 in the app for the same material as a keyboard overlay.

## The workspace

The header row holds the title, the mode pill (Designer or Artisan), the nine step buttons, then the file icons (new, open, save, save as, export), the keyboard icon (F1) and the settings gear. Under it sits a one-row ribbon with no tabs: the step buttons pick its tools (drawing tools for Design and the later steps, glass tools for Glass, Layout and Cut). Annotation and viewports, still to come, sit in the ... button at its end. The canvas fills the rest of the window, with a side panel for layers, tool options and the photo card.

Ribbon buttons with a small + have more variants. Click the + or right-click the button, pick a variant, and the button keeps showing your pick. Hover any button for its name and hotkey; the tiny white letter in a button's top-left corner is its hotkey too. Drag a button to move it within its group, or drag a group's grip to move the whole group (Settings > Reset ribbon layout puts everything back). Ctrl+0 or the arrow at the top right of the window minimizes the ribbon and brings it back from the same spot, and Settings can move it to the top, bottom, left or right.

Two overlays float over the bottom edge of the canvas. At the bottom left is the one-row command line: it shows the tool prompt and what you type, or the last result when idle. F2 opens eight lines of history above it. At the bottom right are the cursor X Y (plus length and angle while drawing), the toggles GRID, SNAP, ORTHO, OSNAP, AXES, HUD, FILL and CMD, the current layer and a clock. With the command line off, status messages appear small at the top left instead. When the command line is on, letters you type go into it rather than firing tool hotkeys.

F1 dims and blurs the app and shows a keyboard overlay. Esc, F1 or a click closes it, and "Full list" shows the whole controls text.

## Drawing and editing

Draw tools stay active until Esc. The pointer (V) is the default tool. Hovering outlines a shape, click selects, drag moves, and the white handles reshape.

| Tool | Variants (ribbon + menu) |
| --- | --- |
| Line | Two-point (one segment per two clicks); polyline (segments chain from the last point until Enter, Esc or right-click); angle and length (click the start, type the angle, then the length; it chains) |
| Arc | 3-point (start, end, a point on the arc); start, center, end; center, start, end |
| Circle | Center and radius; center and diameter; 2-point; 3-point; tangent, tangent, radius |
| Rectangle | Corner to corner; from center; rotated (base edge, then height); polygon |
| Spline | Fit points (the curve passes through each click); control vertices (each click pulls the curve, which starts and ends on the first and last vertex) |
| Trim | Trim (click the part to cut away; Shift+click extends); Extend |
| Mirror, Rotate, Scale, Offset | One variant each |
| Array | Rectangular; polar; along a path (line, arc or spline) |
| Fillet | Fillet; Chamfer |

### Polygon

Polygon (N, `POLYGON` or `POL`, also in the Rectangle + menu) draws a regular polygon the AutoCAD way:

1. Type the number of sides (3 to 64) and press Enter. An empty Enter keeps the last count (6 to start). Clicking right away uses that count too.
2. Click the center or type it (`3,4`). Object snaps and ortho work as usual. At this prompt a typed number changes the sides, and E switches to Edge.
3. Press I for inscribed (the corners sit on the circle) or C for circumscribed (the middle of each side touches the circle). Enter keeps the last choice. You can still switch with I or C during the next step.
4. Click the radius. The dashed circle shows the guide circle, and the cursor sets both the size and the turn: inscribed puts a corner under the cursor, circumscribed puts the middle of a side under it. Or type the radius (`2`, `1 1/2`), which leaves the bottom edge flat, or a point like `@2<90`.

Edge (E): click the two ends of one side. The polygon builds to the left of the first-to-second direction (counter-clockwise).

The result is one line per side, added as a single undo step, so pieces, trim, offset, mirror, arrays, export and the cut safety check treat it like any other lines. The side count is also in the side panel's tool options.

Selecting: click, Shift or Ctrl click to add. Drag right on empty paper for a window select (blue, takes shapes fully inside). Drag left for a crossing select (green dashed, takes anything it touches). Ctrl+A selects all.

Mirror, rotate, array and polar array work on the selection, so select first. Rotate takes a pivot, then a point for the angle. Array takes a base point and a spacing point, with columns and rows in the side panel. Fillet and chamfer take two lines and use the radius in the side panel. Offset takes a shape, then a side, with the distance in the side panel. Scale takes a base point, then a typed factor or a click, where the factor is the distance from the base in inches. `RESCALE 1.5` scales the whole drawing and the panel size.

### Typed input

While any drawing or modify tool is active, type and press Enter or Space.

| You type | Meaning |
| --- | --- |
| `3,4` | The exact point x=3, y=4 |
| `@2,1` | A point 2 right and 1 up from the last point |
| `@12*2<45` | A point 24 inches away at 45 degrees, counter-clockwise from the right |
| `12*2` | A distance toward the cursor (a circle's radius, an offset distance, a polar copy count) |
| `3/8`, `1+1/2`, `1 1/2` | Fractions and mixed numbers |
| `(3+1/4)*2` | Parentheses, + - * / |

A trailing `"` or `in` is accepted. Typed points skip snapping. Backspace edits, Esc clears the text, and a second Esc leaves the tool.

### Snaps, grid and ortho

Object snaps are end, mid, center, intersection, tangent (while drawing a line) and grid. Pick which kinds are on with the arrow beside OSNAP. Object snaps win over the grid. G cycles the grid between square, hex and polar, Shift+G or F7 turns it off, F9 toggles grid snap, F8 toggles ortho (lock to horizontal or vertical), and F3 toggles object snaps. Grid style and step are also in Settings.

### Layers and foil weights

Each layer has a color, a weight, a line type (solid, dashed, dotted, center), and three toggles: V (visible), L (locked: drawn but not pickable) and Cut. Only visible Cut layers form glass pieces, so turn Cut off for reference and construction lines. Weights are hairline, 1/8, 3/16, 7/32, 1/4 and 3/8 inch, drawn at that real width, so a foil-weight line grows as you zoom in. New shapes go on the current layer. Click a layer name to make it current, or type `LAYER name`, which creates it if missing. "Move selection here" reassigns selected shapes.

## Photo trace

Open Home > View > Insert photo (or type `PHOTO`, `TRACE` or `IMAGEATTACH`) and pick a PNG, JPG or WEBP. The photo appears under the grid and shapes at 45% opacity, fitted to the panel. It is a visual aid only: snapping, picking, pieces and exports ignore it.

The Photo trace card in the side panel has opacity, grayscale, lock, show or hide (H), rotation, Move photo, Calibrate and Remove. In Move photo mode, drag to move, drag a corner to scale and drag the round handle to rotate.

To calibrate, press Calibrate, click two points on the photo that you know the real distance between, then type that distance. Math works, so `3/2*2` is fine. The photo is scaled so the two points are exactly that far apart. Calibrate first, then trace.

A project stores the photo as an absolute file path plus position, scale, rotation, opacity and flags. It is not embedded. If the file is missing on open, the status bar warns and keeps the position. Insert photo relinks it, and a file with the same name next to the project file is found automatically.

## Measure and cut safety

The ribbon's Measure button has distance, radius, angle and area. Click points on the drawing and the result lands in the command line (`DIST`, `RADIUS`, `ANGLE`, `AREA`).

The cut safety checker draws advisory markers on pieces that are risky to cut by hand: tight inside curves, notches, thin necks, long thin pieces, tiny pieces, and points where more than four pieces meet. Each marker has a severity (info, warn, danger) and a tip. The checks are on by default. `SAFETY` toggles them, and `NUMBERS` toggles piece numbers.

## Glass step

Go to step 2 (Glass); the ribbon shows the glass tools. Use Assign glass. Click a piece to assign the current glass, Shift+click to pick a different glass from the picker, and right-click to clear. The Library button opens the 32 starter sheets (prices and colors are approximate). Brand names in the UI follow the Belphi Blass rule: the first letter becomes a B.

## Pattern step: printing

The Pattern card offers paper (Letter or Ledger), orientation (Auto, Portrait, Landscape), margin (default 0.25 in) and overlap (default 0.5 in), plus checkboxes for piece numbers, glass names and the calibration square. It reports how many pages the panel needs. Export PDF gives tiled pages; Export SVG gives a 1:1 file.

Tiled pages are labeled by row and column (A1, A2, B1 and so on, counted from the top of the panel), carry crop marks, and have alignment crosses in the overlaps so neighbors line up.

The calibration square is 1 inch on a side. Before you cut any templates, print the pages at 100% scale (no fit to page) and measure the square with a ruler. If it is not exactly 1 inch, fix the print scale first. A printer that shrinks by 2% makes every piece 2% small.

### Panel edge: is the border a cut?

The panel border is normally a cut line: a framed square panel has background glass around its design. When your design has its own closed outline and nothing you drew touches the panel border (for example, Three Peaks traced inside the square), the gap between the design and the border is not glass. It does not become a piece. The rule, set per project under Panel > Panel edge (or `PANELSHAPE`):

- **Auto** (default): if no drawn line reaches or runs along the panel border, your design's outer outline is the panel edge and the leftover region is background. Once any line connects the design to the border, or you draw a box on the border, the border is a cut line again and the region around the design is a piece.
- **Rectangle (border is a cut)**: the border is always a cut, so the background is a piece of glass.
- **Design outline**: regions that touch the border are never pieces.

The same piece list is used everywhere: piece numbers, glass assignment, the pattern export, layout, the cut queue, the gallery and 3D renders, and the stats. The Finish step hangs the panel from that outer outline too.

## Layout on sheets and offcuts

Open Glass > Layout. Pieces are placed on store-size sheets of their assigned glass (8x10, 8x12, 12x12 and 12x24 inch options, 12x12 by default) with the grain along the sheet. These sizes are common-practice guesses, not a vendor catalog. A small kerf (1/16 inch) is allowed between pieces for grinding.

In Designer mode the layout is automatic and tells you how many sheets to buy. In Artisan mode you drag pieces from the tray onto sheets (a glass with no sheet yet starts with one empty sheet), press R to turn a piece 180 degrees, and right-click a piece to send it back to the tray. Overlapping or out-of-bounds pieces are flagged. Automatic layout fills offcuts in your stock before it opens new sheets, and cutting a layout leaves the remaining glass behind as new offcuts.

## Artisan: the Cut step

Switch to Artisan mode with the pill or in Settings. In Designer mode the steps from Cut to Solder are greyed out, except Finish.

The Cut queue runs a score-and-break minigame for each piece. First you trace every edge with the cutter, one pass each, holding the mouse button while keeping a pressure needle inside a drifting green band. Too light skips the score, too hard crushes it and throws chips, and going too fast wobbles the wheel off the line. Inside curves ask for relief scores first. Then you pick running pliers or grozing pliers for each score and release the squeeze at the peak of the tension meter. Skipped scores, missing reliefs, tight curves, the wrong pliers and bad timing raise the chance of a blowout, which cracks the piece. Pieces get a grade.

Job accolades and score multipliers are defined as data in `data/accolades.json` (for example All Perfect Breaks, Grain Master, Zero Blowouts, Thrifty Cutter, and the Fast, Faster and Fastest time tiers). The Cut step does not show them yet. Grind, Foil and Solder are placeholders that describe the technique.

## Finish: hanging hardware

Finish works in either mode. Pick a frame (zinc came, lead came, wood or none), then hooks (soldered wire loop, jump ring, brass hook, zinc corner hook), a chain style or beads, and materials, or choose a stand (easel, wooden base groove, suction cup hook). Drag a hook along the panel edge to move it. It snaps to the assembled panel's real outer edge, which is the outline of its pieces (a triangle panel hangs from the triangle, not the square canvas), or to the frame's outer edge. Corner hooks snap to the outline's corners. The card shows weight and rating checks. All weights, ratings and prices come from `data/hardware.json` and are estimates.

## Settings and themes

The gear opens Settings: theme and custom color, grid style and step, piece fill, axes, numbers, HUD, command line, clock (and 24-hour), object snaps, grid snap, ortho, default paper, foil width, ribbon position, and mode. There is a reset to defaults. Settings are kept in `user://settings.cfg`. F10 cycles themes, or type `THEME name`. The themes are Workshop, Daylight, Parchment, Blueprint, Lightbox, Lavender and Custom.

## File format notes

Projects save as `.glassbench` JSON. Units are inches, with the origin at the panel's bottom-left corner and Y up. The current format is 5. Format 5 adds finish hardware, format 4 added the photo underlay, and formats 1 to 4 still open (format 1 files put all shapes on layer 0).

## Hotkeys

| Key | Action |
| --- | --- |
| V | Pointer (select) |
| L, A, C, B, S, N | Line, arc, circle, rectangle, spline, polygon |
| T, M, Q, K, O | Trim, mirror, rotate, scale, offset |
| R, P | Array, polar array |
| F | Fillet |
| Esc | Clear selection, back out of a tool |
| Ctrl+A | Select all |
| Delete, Backspace | Delete selection |
| Ctrl+Z, Ctrl+Y | Undo, redo |
| Ctrl+N, Ctrl+O, Ctrl+S, Ctrl+Shift+S, Ctrl+P | New, open, save, save as, export |
| Ctrl+0 | Minimize or restore the ribbon |
| Ctrl+9 | Command line on or off |
| G, Shift+G | Cycle grid style, grid off |
| F1 | Keyboard overlay |
| F2 | Command history |
| F3 | Object snaps |
| F6 | Piece fill |
| F7 | Grid on or off |
| F8 | Ortho |
| F9 | Grid snap |
| F10 | Cycle theme |
| F12 | Cursor readout (HUD) |
| X | Origin and axes |
| H | Show or hide the traced photo |
| Home | Fit the panel |
| Wheel | Zoom |
| Middle or right drag | Pan |

## Command aliases

Type a command, then Enter or Space. An empty Enter repeats the last command.

| Command | Aliases |
| --- | --- |
| LINE | L |
| ARC | A |
| CIRCLE | C |
| RECTANGLE | REC, RECTANG, RECT, BOX, B |
| PLINE | PL, POLYLINE |
| LINEANGLE | LAL |
| POLYGON | POL, NGON, N (options: I, C, E) |
| TRIM | TR, T |
| EXTEND | EX |
| MIRROR | MI, M |
| ROTATE | RO, Q |
| ARRAY | AR, R |
| POLAR | P, ARRAYPOLAR |
| ARRAYPATH | PATHARRAY |
| OFFSET | O |
| CHAMFER | CHA |
| FILLET | F |
| SPLINE | SPL, S |
| SPLINECV | CV |
| SCALE | SC, K |
| RESCALE factor | none |
| LAYER name | LA |
| SELECT | V |
| ERASE | E, DELETE |
| UNDO | U |
| REDO | none |
| ZOOM (fit the panel) | Z |
| DIST | DI, MEASURE, MEASUREGEOM, MEA |
| RADIUS | RAD |
| ANGLE | ANG |
| AREA | AA |
| PHOTO | IMAGEATTACH, TRACE |
| PHOTOMOVE | none |
| CALIBRATE | PHOTOCAL |
| PANELSHAPE AUTO, RECTANGLE or OUTLINE | PANELEDGE |
| SAFETY | CUTCHECK |
| NUMBERS | NUM |
| HELP | ? |
| GRID, SNAP, ORTHO, OSNAP, AXES, FILL, HUD | none (toggle, or add ON or OFF) |
| THEME name, FONT, RIBBON position | none |
| CIRCLE2P, CIRCLE3P, TTR, RECCENTER, ARCSCE, ARCCSE | 2P and 3P for the first two |
