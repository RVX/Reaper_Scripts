# Mazon Tactile 2D Panner

A live spatial-composing panner for **tactile / vibration systems** (transducers, shakers, floors, seats) inside REAPER.
It takes up to **4 sound sources** and spreads them over up to **64 speakers** (transducers) laid out on a 2D plane, with
moving trajectories, scene crossfades, recorded gestures, leader/follower motion, 10 panning laws,
per-speaker trims and soundcard routing.

- File: `Effects/mazon_effects/Mazon_Tactile_2D_Panner.jsfx`
- Helpers (optional, Lua): `Scripts/Mazon_Tactile/Mazon_Tactile_Bridge.lua`, `Mazon_Tactile_Routing_Setup.lua`
- OSC worker (optional, Python standard library): `Scripts/Mazon_Tactile/Mazon_Tactile_OSC.py`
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
13. [Ideas for live composition](#ideas-for-live-composition)
14. [Things to watch for](#things-to-watch-for)
15. [Compose: scenes, gestures and followers](#compose-scenes-gestures-and-followers)
16. [OSC configuration and reference](#osc-configuration-and-reference)

---

## Feature overview

| Area | What you get |
|---|---|
| **Sources** | 1–4 sources, each with its own position, spread, input channel, colour and trajectory. Add with `+ ADD`, delete with `x`. |
| **Speakers** | Rectangular grids from 2×1 up to 64×64, or free layouts (Mono, Stereo, LCR, Quad, 5.0, 5.1, 7.1, Hexagon, Octophonic, Ring 12/16, Line 4/8, Corners + Center, Custom) with up to 64 speakers. |
| **Speaker editing** | MOVE mode: drag, snap, add, delete and **lock** speakers (ReaSurroundPan style). 8 user layout presets. |
| **Panning** | 10 laws picked from visual tiles: Solid DBAP, Ring, VBAP, Nearest, Inverse Distance, Gaussian, Line/Bar, Ripple, Scatter, Diffuse. |
| **Smoothness** | Raised-cosine gain law, per-sample gain glide and power normalisation, so moving sources never click. |
| **Trajectories** | 16 moving modes per source: loops, Swarm, Lorenz and Rössler attractors, Pendulum and Epicycloid. Log-speed fine control, exact numeric speed, rotation, pause, FRAME/FREE and **morph** between shapes. |
| **Visual feedback** | Live speaker levels, source-to-speaker "spider-net" lines, PATTERN contour view of the radiation, hover tool-tips. |
| **Output** | Per-speaker trim (wear compensation), master gain, stereo headphone preview. |
| **Routing** | Auto (base out + row-major / serpentine) or Custom speaker → output map, one-click hardware sends, IEM-style source child tracks, JSON import/export. |
| **Composition** | 8 project-saved scenes, timed recall, manual A/B crossfade, one recorded gesture per source, acyclic leader/follower chains with offset and lag. |
| **OSC** | ROUTING → OSC: receiver/sender, ports, destination, prefix, interval, flush and activity lights. Localhost by default; optional LAN. Requires Bridge + Python 3, no pip packages. |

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
4. For very slow movement, right-click SPEED, type `0.0005`, then press Enter: one loop takes 2,000 seconds.
   Shift-drag or Shift-wheel over SPEED makes fine adjustments. PAUSE freezes motion without changing its speed.
5. Toggle **FRAME** to **FREE** to let the trajectory leave the speaker area. The arena automatically zooms out;
   the inner square marks the original arena. This changes actual panning coordinates, not just the drawing.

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
|   speakers, sources, paths,     |  | [PANNER][ROUTING][COMPOSE] |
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
  keyboard controls for the current tab (PANNER, ROUTING or COMPOSE) and what the selected source is doing right now.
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
| SWARM | weave complexity of one source's organic, looping motion (not extra voices) |
| LORENZ | index 1–8 sets rho = 24 + 1.5 × index |
| ROSSLER | index 1–8 sets c = 4.5 + 0.25 × index |
| PENDULUM | damping of a repeating, re-excited pendulum-like gesture |
| EPICYCLOID | cusp count |

| Control | Range | Meaning |
|---|---|---|
| FORWARD / REVERSE | – | Direction of looping paths; disabled for attractors |
| SPEED | logarithmic bar: 0.0001–4 Hz | Loops per second; also displays seconds per loop |
| TIME SCALE | same numeric range | For Lorenz/Rössler: simulation time scale, not a repeat frequency |
| PAUSE / RESUME | per source | Holds phase, attractor evolution and an in-progress morph; retains speed |
| FRAME / FREE | per source | Clamp to speaker-area bounds / allow outside coordinates with auto-fit view |
| SIZE | 0.02–0.95 | Size of the path |
| ASPECT (X:Y) | 0.25–2.5 | Stretch horizontally / vertically |
| ROTATE | 0–360 degrees | Rotate the path around its source anchor |
| MORPH TIME | 0–10 s | Glide time when the shape or its settings change |

The trajectory moves **around the source position**, so you can still drag the source while it orbits.
Controls which do not apply to the selected trajectory stay visible but dimmed and cannot be changed.

### Slow motion and precision

- The SPEED bar is logarithmic, giving slow movements as much space as fast ones.
- **Shift + drag** adjusts speed at one tenth of the normal drag sensitivity.
- **Wheel over SPEED** changes it proportionally; **Shift + wheel** makes ten-times-finer steps.
- **Right-click SPEED**, type a decimal value, then Enter to set it exactly; Backspace edits and Esc cancels.
  Zero stops the clock. Host automation retains speed in Hz (no conversion of existing automation);
  slider resolution is now 0.000001 Hz. The logarithmic bar starts at 0.0001 Hz, while numeric entry
  also permits slower positive values.
- Examples: `0.01 Hz` = 100 seconds/loop, `0.001 Hz` = 1,000 seconds/loop,
  `0.0001 Hz` = 10,000 seconds/loop. Speed does not enforce constant physical velocity:
  size, aspect and shape complexity also affect how far a source travels per second.

### Boundaries and attractors

- **FRAME** is the default and preserves the previous DSP clamping: grids use the outer speaker
  coordinates, and a one-row grid projects the source onto that row. The marker and path now show
  those same clamped positions instead of displaying a different path from the audio.
- **FREE** removes coordinate clamping in both DSP and path drawing. The auto-fit view changes
  only screen scale; it does not move speakers, change distances or change the sound by zooming.
  Source anchors and speaker editing remain within the original arena.
- Outside the array, the selected panning law still determines the result. Power normalization
  remains active, so FREE does **not** automatically fade a source to silence as it leaves the rig.
  VBAP can still resolve to an edge pair and Nearest to one speaker.
- Lorenz and Rössler are continuously integrated, non-looping attractors with a bounded 2D
  projection. Their arena path is a recent-motion trail, not a prediction. Their tile drawings
  are characteristic examples; they do not predict the exact current trajectory or DETAIL setting.
  Reverse is disabled because integrating dissipative attractors backwards is unstable.
- Pause/resume retains the current attractor state. Project reload/recompile restarts its
  simulation; position histories and exact chaotic state are not serialized.
- Rotation and the other trajectory settings are saved with the project/preset. Layout JSON
  remains a speaker-routing format, not a composition/trajectory preset.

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
| Shift + drag over SPEED | Fine logarithmic speed adjustment |
| Wheel / Shift + wheel over SPEED | Proportional / fine speed adjustment |
| Right-click SPEED | Type an exact decimal speed, Enter to confirm / Esc to cancel |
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
| 59–62 | Source 1–4 boundary/pause flags: 0 Frame, 1 Free, 2 Frame paused, 3 Free paused |

Slider 63 is an internal OSC session identifier: do not automate, learn or edit it.
Speaker positions, locks, custom map, trims, trajectory rotation, per-mode settings and composition data are stored
with the project / preset (not as user automation sliders).

## Ideas for live composition

Try these with the existing COMPOSE controls:

- **Slow scene arc:** save a focused static scene and a wide moving scene; recall the second with a 60-second fade.
- **Live A/B instrument:** save two scenes with different source arrangements, arm A/B and perform the crossfade by hand.
- **Stretch a gesture:** record a six-second hand movement and play it at 0.1x for a one-minute loop.
- **Following wave:** S2 follows S1, S3 follows S2; increase follow time and use small offsets for a moving trail.

Possible future additions (not implemented):

- **Phase / trigger controls:** launch, align or offset the looping sources from a MIDI pad or the project timeline.
- **Additional relationships:** orbit around another source, attraction and repulsion with adjustable strength.
- **Tempo and distance modes:** beat/bar durations for loops, or physical travel-speed targets after calibrating room dimensions.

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
- **Full recompile/reset** is a destructive development reset, not a normal reload: save a project/preset backup
  before using it. Do not use it to update a live performance instance.

---

## Compose: scenes, gestures and followers

The **COMPOSE** tab keeps the arena available for dragging. Select S1–S4 using the source chips above the controls.
Scene commands, gesture recording/playback and follower positions run on the audio thread: REAPER must process
audio through the FX. A pending command displays **WAITING FOR AUDIO PROCESSING**.

### Eight scenes and timed recall

1. Arrange your sources and motion in PANNER.
2. In COMPOSE, select a slot **1–8** and press **SAVE**. An asterisk marks a saved slot. SAVE replaces that slot.
3. Make another arrangement and save it into a different slot.
4. Select a saved slot, set **SCENE FADE** (0–60 seconds), then press **RECALL**.
   The header displays progress; zero seconds recalls immediately.
5. **HOLD** stops the scene transition at its current settings. It does not stop trajectories or gesture playback.

Scenes contain each source's anchor X/Y, spread, trajectory settings, rotation, FRAME/FREE and pause flags,
leader/offset/follow time, gesture play state and rate; plus panning mode/parameters, master gain and trajectory morph time.
They deliberately exclude source count, audio input assignments, filters, speakers, output maps, calibration trims
and preview routing. Recall does not add/remove sources or alter hardware configuration.

Continuous values interpolate with an eased timed fade. Discrete choices (trajectory/panning mode, direction,
detail, boundary/pause, leader and gesture play state) switch at halfway; normal trajectory/gain smoothing still applies.
Scene timing and trajectory morph timing are separate: changing motion shape can keep gliding after the scene fade.
Scenes store motion configuration, not exact oscillator phase, attractor simulation state or a frozen effective position.

### Manual A/B crossfade

Choose saved **A** and **B** slots, press **ARM A/B CROSSFADE**, then move the A/B bar.
The fader directly interpolates their settings; discrete choices switch at its midpoint.
Press the armed button again or **HOLD** to release it.
Dragging a source or editing normal source controls also cancels scene fading for manual takeover.

Scenes refer to source numbers, not track identities. After deleting/reordering sources, review existing scenes:
they are not rewritten to follow the removed source. Recall rejects scenes whose active follower links would be invalid.

### Hand-drawn gestures

1. Select a source that is not following another source.
2. Press **REC NEW**, then drag that source around the arena. Recording replaces its previous gesture and turns
   its trajectory off; it is not overdubbing.
3. Press **STOP** to finish. There is one recording per source, sampled at 50 Hz, up to 60 seconds
   (3,001 points). At the limit, recording stops automatically.
4. Press **LOOP** to replay; adjust **GESTURE RATE** from 0.1x to 4x.
5. **STOP**, or toggling LOOP off, holds its current playback position. Dragging takes over manually.
   PANNER's **PAUSE/RESUME** can freeze/resume gesture playback without losing its rate.

The last part of the recording blends back to its first point to soften the loop seam.
Playback overrides that source's trajectory. FRAME/FREE still determines boundary handling.
Recordings and play/rate settings are saved with the project/preset; playback restarts at the beginning on load.
A scene stores gesture play/rate, not another copy of the points: replacing a gesture changes what all scenes replay.
Four full recordings increase saved state size.

### Leader/follower motion

Select the follower, then choose its leader (**S1–S4**) under **FOLLOW**. **OFF** restores independent motion.
A follower targets the leader's final position, plus its own **OFFSET X/Y**, and smooths toward it over **FOLLOW TIME**.
Offsets use normalized arena coordinates: X increases rightward; Y increases downward.
One unit is half the original arena width/height.

FOLLOW TIME is an exponential time constant, not a delayed position recording: after one time constant a follower
covers about 63% of a stationary target change; zero follows immediately.
Chains are allowed, including leaders with higher source numbers. Self-following, cycles and inactive leaders are rejected.
Following overrides the follower's own trajectory/gesture motion; its own configuration remains available after detaching.
Its FRAME/FREE flag still applies. Source chips and arena labels show **FOLLOW S…** or **GESTURE** when appropriate.
Deleting a source shifts later sources and their recordings/settings together, renumbers surviving leader links,
and detaches sources that followed the deleted leader.

---

## OSC configuration and reference

### Setup

1. Keep `Mazon_Tactile_OSC.py` beside the updated `Mazon_Tactile_Bridge.lua` in `Scripts/Mazon_Tactile`.
2. Install Python 3 if necessary and make its launcher available on PATH. Windows probes `py -3`, `python3`, then
   `python`; macOS/Linux probe `python3`, then `python`. The worker uses only the standard library: no pip installation.
3. Restart the Bridge if an older version is running.
4. Open **ROUTING → OSC**. PATCH contains the existing speaker/output controls.
5. Set **LISTEN PORT** (default 9000), **IP** (default `127.0.0.1`), **SEND PORT** (9001),
   **OSC ADDR** prefix (`/MazonTactile`) and **INTERVAL ms** (100; allowed 10–2000).
6. Press **OPEN RX** to listen and/or **CONNECT TX** to send. After editing a running configuration, press **APPLY SETTINGS**.
   Port fields accept click-and-type numeric entry. IP/prefix fields start a fresh entry on click; Enter accepts, Esc cancels.

The destination must be a numeric IPv4 address, not a hostname. The prefix is a case-sensitive ASCII OSC address
prefix, up to 63 characters, starting with `/`, with no trailing slash, spaces or OSC pattern characters.
Receiver and sender can run independently. **FLUSH PARAMS** sends a complete supported-parameter snapshot.
**STOP OSC** closes both. Saved settings do not automatically start networking when loading a project/preset.

### Lights and lifecycle

- **Grey:** socket off/offline. **Green:** socket open/configured. **Bright green pulse:** activity.
  The counters show accepted RX commands and transmitted TX messages; error/status text explains failures.
- UDP has no connection acknowledgement. A green TX light confirms local sending, **not remote receipt**.
- Only one panner across all open projects owns the OSC session. A second instance cannot silently take it over;
  stop the current owner first.
- The Bridge follows the owning track/FX identity, not just its FX slot number.
  Removing/reloading that FX, loading a preset or stopping the Bridge ends the session.
  Closing only its GUI does not stop OSC.
- The worker exits if the Bridge heartbeat stops for five seconds. Long blocking dialogs can therefore stop OSC;
  close the dialog and restart/apply the session.

### Addresses

Replace `/MazonTactile` below if you change the prefix. Source and scene numbers are one-based.
Parameter messages take exactly one OSC float32 or int32 argument:

| Address | Value |
|---|---|
| `/MazonTactile/source/1/x` | -1..1 (left..right) |
| `/MazonTactile/source/1/y` | -1..1 (top..bottom) |
| `/MazonTactile/source/1/spread` | 0.01..1.5 |
| `/MazonTactile/source/1/speed` | 0..4, native trajectory speed (Hz for loops; time scale for attractors) |
| `/MazonTactile/master` | -24..12 dB |
| `/MazonTactile/scene/1/recall` | No argument uses current SCENE FADE; one argument sets 0..60 seconds |

Use `/source/2/…`, `/source/3/…`, `/source/4/…` for other active sources and `/scene/2/recall` through
`/scene/8/recall` for other saved scenes. Source-count changes are not exposed through OSC.
The sender publishes the supported source parameters and master value, not scene-recall commands.
Only immediate OSC bundles are supported; future-timestamp bundles, unsupported paths/types, inactive sources,
non-finite or out-of-range values are rejected with status errors.
Scene recalls also require audio processing and a valid saved scene.
OSC source X/Y and speed edits change the native source settings; followers and gesture playback still take priority.

### Localhost and LAN

By default the receiver binds only to `127.0.0.1` and the sender refuses non-loopback destinations.
For another computer, explicitly enable **LAN**, enter its IPv4 destination and apply settings.
LAN binds the receiver to all IPv4 interfaces. Use only a trusted network: OSC here has no authentication or encryption.
Do not expose the port to the public internet. Any firewall exception is your own deliberate system configuration.
