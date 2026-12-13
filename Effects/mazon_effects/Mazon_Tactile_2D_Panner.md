# Mazon Tactile 2D Panner

A live spatial-composing panner for **tactile / vibration systems** (transducers, shakers, floors, seats) inside REAPER.
It takes up to **4 sound sources** and spreads them over up to **64 speakers** (transducers) laid out on a 2D plane, with
moving trajectories, 10 panning laws, per-speaker trims and soundcard routing.

- File: `Effects/mazon_effects/Mazon_Tactile_2D_Panner.jsfx`
- Helpers (optional, Lua): `Scripts/Black_smoker_scripts/Mazon_Tactile_Bridge.lua`, `Mazon_Tactile_Routing_Setup.lua`
- Band: **0.1 – 100 Hz** (sub-HPF + tactile LPF built in)

---

## Contents

1. [Feature overview](#feature-overview)
2. [Quick start tutorial](#quick-start-tutorial)
3. [The interface](#the-interface)
4. [Speaker layouts](#speaker-layouts)
5. [Sources](#sources)
6. [Trajectories](#trajectories)
7. [Panning modes](#panning-modes)
8. [Filters and output](#filters-and-output)
9. [Routing: speakers to soundcard outputs](#routing-speakers-to-soundcard-outputs)
10. [Lua helpers](#lua-helpers)
11. [Mouse and keyboard reference](#mouse-and-keyboard-reference)
12. [Automation parameters](#automation-parameters)
13. [Things to watch for](#things-to-watch-for)

---

## Feature overview

| Area | What you get |
|---|---|
| **Sources** | 1–4 sources, each with its own position, spread, input channel, colour and trajectory. Add with `+ ADD`, delete with `x`. |
| **Speakers** | Rectangular grids from 2×1 up to 64×64, or free layouts (Mono, Stereo, LCR, Quad, 5.0, 5.1, 7.1, Hexagon, Octophonic, Ring 12/16, Line 4/8, Corners + Center, Custom) with up to 64 speakers. |
| **Speaker editing** | MOVE mode: drag, snap, add, delete and **lock** speakers (ReaSurroundPan style). 8 user layout presets. |
| **Panning** | 10 laws picked from visual tiles: Solid DBAP, Ring, VBAP, Nearest, Inverse Distance, Gaussian, Line/Bar, Ripple, Scatter, Diffuse. |
| **Smoothness** | Raised-cosine gain law, per-sample gain glide and power normalisation, so moving sources never click. |
| **Trajectories** | 11 shapes (Orbit, Spiral, Raster, Lissajous, H-Line, V-Line, Figure 8, Rose, Square, Star, Wander) per source, with speed, size, aspect, detail, direction and **morph** between shapes. |
| **Visual feedback** | Live speaker levels, source-to-speaker "spider-net" lines, PATTERN contour view of the radiation, hover tool-tips. |
| **Output** | Per-speaker trim (wear compensation), master gain, stereo headphone preview. |
| **Routing** | Auto (base out + row-major / serpentine) or Custom speaker → output map, one-click hardware sends, IEM-style source child tracks, JSON import/export. |

---

## Quick start tutorial

### 1. Build the track layout (recommended)

1. Install the helpers once: in REAPER, *Actions → Show action list → New action → Load ReaScript*, and load
   `Mazon_Tactile_Routing_Setup.lua` and `Mazon_Tactile_Bridge.lua`.
2. Run **Mazon_Tactile_Routing_Setup.lua**. It asks for the number of sources, grid columns / rows, the first speaker
   soundcard output (default 3) and the preview L output (0 = none), then creates:
   - a parent track **Tactile Panner** with the plugin,
   - child tracks **Tactile Src 1..n** (one per source, in order) feeding panner inputs 1..n,
   - hardware sends so **panner OUT k = soundcard output k**,
   - optionally a stereo preview pair (e.g. outs 1/2 for headphones).
3. Put your sound on the **Tactile Src** tracks. Each one is coloured like its source in the panner.

> Manual alternative: insert the JSFX on a track, give the track enough channels (up to 64), and route
> the source tracks into track channels 1–4.

### 2. Choose your speakers

1. Open the plugin, stay on the **PANNER** tab.
2. Click **LAYOUT: … v** and pick a grid or a standard layout (e.g. *Quad*, *Octophonic*).
3. For a grid, set **COLS** and **ROWS** (click the number and type, or use `-` / `+`).
4. If your real speakers are placed differently, press **MOVE** and drag them into place. Right-click a speaker to **lock** it.

### 3. Place and move a source

1. Drag the coloured source in the arena. Double-click resets it to the centre.
2. Use the **mouse wheel** (or the **SPREAD** bar) to make the source wider or more focused.
3. Pick a **TRAJECTORY** tile (e.g. Orbit), then shape it with SPEED, SIZE, ASPECT and DETAIL.
   Changing the shape while it runs glides over **MORPH TIME** seconds instead of jumping.

### 4. Pick a panning mode

Click one of the 10 **PANNING** tiles. Hover a tile to read what it does. Modes with settings show two bars (A / B) underneath.

### 5. Send it to the soundcard

1. Go to the **ROUTING** tab.
2. **AUTO**: set **AUTO BASE OUT** (e.g. 3 when outs 1/2 are your stereo monitors) and the AUTO ORDER.
   **CUSTOM**: click a speaker, then click an output to assign it.
3. Start **Mazon_Tactile_Bridge.lua** (status shows *Helper: running*) and press **APPLY TO SOUNDCARD**.

### 6. Tune the speakers

Hover a speaker and use **Shift + wheel** to trim it in 0.5 dB steps (worn transducers can be pushed up).
Right-click resets it to 0 dB. **RESET ALL TRIMS** is in ROUTING.

---

## The interface

```
+---------------------------------+  +---------------------------+
|                                 |  | MAZON TACTILE PANNER      |
|          ARENA (2D plane)       |  | layout | speakers | map   |
|   speakers, sources, paths,     |  | [PANNER] [ROUTING]        |
|   spider-net lines, patterns    |  | S1  S2  S3  + ADD         |
|                                 |  | LAYOUT v | MOVE | PATTERN |
|                                 |  | COLS / ROWS               |
|                                 |  | SPREAD                    |
|                                 |  | TRAJECTORY tiles + bars   |
|  hint bar (what the mouse does) |  | HPF | LPF, MASTER         |
+---------------------------------+  | PANNING tiles + A / B     |
                                     +---------------------------+
   (? at the top-right of the panel opens the help layer)
```

- **Arena**: speakers are squares (grid) or dots (free layouts). Brightness = live level. Thin coloured lines link each
  source to the speakers it is feeding (the "spider-net"). Dashed paths show each source's trajectory.
- **Hover a speaker** for a tool-tip: output number, trim and how much each source feeds it.
- **Hint bar** (bottom of the arena) always tells you what clicking / wheeling does right now.
- **PATTERN** draws contour lines of the active panning law around the selected source, so you can see the radiation shape.
- **? button** (top-right of the panel, or **F1** / **?** key): toggles a help layer over the arena with the mouse and
  keyboard controls for the current tab (PANNER or ROUTING) and what the selected source is doing right now.
  **OPEN FULL GUIDE** opens this document as a page in your web browser (needs the Bridge running). **F1**, **?**, **Esc** or **CLOSE** hides the help.

---

## Speaker layouts

| Layout | Use |
|---|---|
| **GRID** (cols × rows) | Floors, walls, seat matrices. 2–64 columns × 1–64 rows (up to 4096 nodes, 64 routed outputs). |
| **MONO, STEREO, LCR** | Small rigs, tests. |
| **QUAD, 5.0, 5.1, 7.1** | Standard commercial layouts. |
| **HEXAGON, OCTOPHONIC, RING 12, RING 16** | Circular arrays. |
| **LINE 4, LINE 8** | Corridors, benches, bars. |
| **CORNERS + CENTER** | Platforms / stages. |
| **USER 1–8** | Your own saved layouts (needs the Bridge running). |

**MOVE mode** (button next to LAYOUT):

- Drag a speaker to move it, **Ctrl** snaps to a 0.05 grid.
- **Alt + click** on empty space adds a speaker (max 64).
- **Del** while hovering deletes it.
- **Right-click** locks / unlocks it (padlock icon). Locked speakers can't be moved or deleted.
- Moving a speaker of a grid converts the grid into a free (custom) layout.

---

## Sources

- The chip row shows **S1–S4** in their colours (cyan, amber, magenta, lime). Click a chip to select, `x` to delete,
  **+ ADD** to create the next one. Deleting shifts later sources down and keeps their settings.
- All active sources and their trajectories stay visible; the selected one is highlighted.
- Each source reads its own **input channel** (1–4), set in ROUTING or by the source child tracks.
- **SPREAD** (0.01–1.5) sets how wide the source is. Mouse wheel changes it in fine multiplicative steps.

---

## Trajectories

Pick a shape from the tiles (each tile previews the shape; the selected one shows a moving dot).

| Shape | DETAIL controls |
|---|---|
| OFF | – |
| ORBIT | – |
| SPIRAL | number of turns |
| RASTER SCAN | number of scan lines |
| LISSAJOUS | N (ratio N : N+1) |
| H-LINE / V-LINE | – |
| FIGURE 8 | – |
| ROSE | K (petals) |
| SQUARE | – |
| STAR | points (N + 3) |
| WANDER | complexity |

| Control | Range | Meaning |
|---|---|---|
| FORWARD / REVERSE | – | Direction of travel |
| SPEED | 0–4 Hz | Laps per second |
| SIZE | 0.02–0.95 | Size of the path |
| ASPECT (X:Y) | 0.25–2.5 | Stretch horizontally / vertically |
| MORPH TIME | 0–10 s | Glide time when the shape or its settings change |

The trajectory moves **around the source position**, so you can still drag the source while it orbits.

---

## Panning modes

Pick a mode by clicking its tile. Each tile is a live miniature of how that mode lights speakers around a moving source.
**Each mode remembers its own A / B settings.** Switching modes glides the gains, so it never clicks.

| Mode | Character | A | B |
|---|---|---|---|
| **SOLID DBAP** | Smooth blob, SPREAD = size. The default. | – | – |
| **RING** | Energy on a ring at the SPREAD radius around the source. | – | – |
| **VBAP** | Sharpest point: only the 2–3 speakers around the source. Pairwise on lines / outside the array. | – | – |
| **NEAREST** | One speaker at a time; short fade when it snaps, with hysteresis so it doesn't chatter. | – | – |
| **INVERSE** | Classic distance-based DBAP. | Rolloff 1–18 dB per doubling | Blur 0–0.5 |
| **GAUSSIAN** | Soft round focus, SPREAD = size. | – | – |
| **LINE / BAR** | A wall of vibration through the source. Drawn as a bar in the arena. | Length 0–2 | Angle 0–180° |
| **RIPPLE** | Further speakers hear the source later: pulses travel outward. Animated rings in the arena. | Wave time 0.02–1 s | Falloff 0–12 dB per doubling |
| **SCATTER** | Random grains on speakers inside the spread. | Rate 0.5–30 Hz | Grains 1–6 |
| **DIFFUSE** | Focused source blended with a slowly drifting bed on every speaker. | Drift 0.02–2 Hz | Amount 0–100 % |

Tips:

- For **pin-point** localisation use VBAP or NEAREST, or SOLID with a small SPREAD.
- For **body / room** feeling use GAUSSIAN or DIFFUSE.
- **RIPPLE** and **SCATTER** are compositional effects; combine them with slow trajectories.

---

## Filters and output

| Control | Range | Notes |
|---|---|---|
| HPF | 0.1–25 Hz | Removes DC / sub-sonic drift. |
| LPF | 20–100 Hz | Keeps the signal in the tactile band. |
| MASTER GAIN | −24 to +12 dB | After the panner, before the speaker trims. |
| Speaker trim | per speaker, 0.5 dB steps | Shift + wheel over a speaker; right-click = 0 dB. |
| Stereo preview | off / outputs L–R | Folds the field down to a stereo pair for headphones. |

---

## Routing: speakers to soundcard outputs

The panner writes speaker *n* to a **track channel**; the Bridge creates hardware sends so **track channel k → soundcard output k**.
So "OUT 5" in the panner is literally soundcard output 5.

**AUTO map**

- **AUTO BASE OUT**: first output used. Example: outs 1/2 are monitors → base out **3**, speaker 1 → out 3.
- **AUTO ORDER**: *Row-major* (each row left → right) or *Serpentine* (every other row reversed, shorter cable runs).

**CUSTOM map**

- Click a speaker (or use the arrow keys), then click an output in the output grid. Right-click an output clears it.
- **COPY AUTO** starts from the auto map, **FILL > SEL** numbers the following speakers in order from the selection,
  **CLEAR ALL** empties the map. Del clears the selected speaker.
- The output grid shows each output's trim as a bar (amber = boosted, blue = cut).

**Buttons that need the Bridge** (`Helper: running`):

| Button | Does |
|---|---|
| APPLY TO SOUNDCARD | Rebuilds the hardware sends (OUT n = HW OUT n), plus the stereo preview pair. |
| SRC TRACKS | Creates / updates the IEM-style child tracks *Tactile Src 1..n* in order, coloured like the sources. |
| EXPORT JSON / IMPORT JSON | Saves / loads the full layout (speakers, locks, map, trims) as `.json` in `Data/MazonTactile_Layouts`. |
| LAYOUT menu → User presets | Saves / loads 8 user layouts in `Data/MazonTactile_Layouts/UserPresets/slotN.json`. |
| ? → OPEN FULL GUIDE | Opens `Mazon_Tactile_2D_Panner.md` with your default app for `.md` files. |

---

## Lua helpers

JSFX plugins can't create tracks, sends or files, so two small Lua scripts do that. They talk to the plugin through shared
memory (`gmem` name `MazonTactile`), so you keep working from the plugin GUI.

| Script | Run | Purpose |
|---|---|---|
| **Mazon_Tactile_Routing_Setup.lua** | Once per project / rig | Builds the parent + child track structure and hardware sends. With a panner track selected it only rebuilds parameters and sends. |
| **Mazon_Tactile_Bridge.lua** | Start once, stays running (run again to stop) | Executes the ROUTING buttons, user presets, JSON, and keeps source tracks coloured / named after their source. |

---

## Mouse and keyboard reference

**Arena (normal mode)**

| Action | Result |
|---|---|
| Click / drag near a source | Select and move it |
| Shift + drag | Fine move (¼ speed) |
| Double-click | Source back to centre |
| Wheel | Spread of the selected source |
| Shift / Alt + wheel over a speaker | Speaker trim ±0.5 dB |
| Right-click a speaker | Trim back to 0 dB |

**Arena (MOVE mode)**

| Action | Result |
|---|---|
| Drag a speaker | Move it (Ctrl = snap) |
| Alt + click empty space | Add a speaker |
| Del over a speaker | Delete it |
| Right-click a speaker | Lock / unlock |

**Number fields** (COLS, ROWS, SPEAKERS, BASE OUT): click, type digits, **Enter** to confirm, **Esc** to cancel, **Backspace** to edit.

**ROUTING**: arrow keys move the selected speaker (in free layouts they jump to the nearest speaker in that direction), Del clears its output.

---

## Automation parameters

All main controls are JSFX sliders, so they can be automated, MIDI/OSC-learned or modulated:

| Slider | Parameter |
|---|---|
| 1 | Active source |
| 2–13 | Source 1–4 X, Y, Spread |
| 14 | Panning mode |
| 15, 16, 24, 25, 28, 29 | Source 1 trajectory mode, speed, size, aspect, detail, direction |
| 38–55 | Source 2–4 trajectory (same 6 parameters each) |
| 17, 18 | HPF, LPF |
| 19 | Rolloff focus |
| 20 | Master gain |
| 21 | Number of active sources |
| 22, 23 | Grid columns, rows |
| 26, 27, 30 | Auto order, base out, map mode |
| 31–34 | Source 1–4 input channel |
| 35, 36 | Stereo preview on/off, preview output |
| 56 | Morph time |
| 57, 58 | Panning mode parameters A, B |

Speaker positions, locks, custom map, trims and per-mode settings are stored with the project / preset (not as sliders).

---

## Things to watch for

- **CPU-heavy modes** are flagged in the GUI with an amber **CPU** badge on their tile; the PANNING header turns amber
  (`! CPU HEAVY`) when the current setup is expensive:
  - **RIPPLE**: one delay-line read per speaker per source, every sample. Flagged at speakers × sources ≥ 512 (e.g. 16×16 with 2 sources).
  - **DIFFUSE**: with a high amount every speaker plays all the time. Flagged at amount > 30 % with ≥ 256 speakers.
- **Source markers only move while REAPER processes audio** through the plugin (transport playing or track
  record-armed / monitored). If markers look frozen, check that first.
- **Hardware routing needs the Bridge**: the ROUTING buttons show *Helper: not running* until `Mazon_Tactile_Bridge.lua` is started.
- **Grids above 64 nodes**: only 64 outputs exist. Speakers without an output (beyond OUT 64, or unassigned in CUSTOM)
  are drawn but not processed, so they are silent.
- **Small windows**: the panel is designed for a GUI of about 900 × 740 px. Below ~720 px height the bottom edge may be clipped.
- **Mirrored / moved speakers**: in free layouts the ROUTING view draws speakers at their real positions; output
  numbers follow the map, not the screen order.
