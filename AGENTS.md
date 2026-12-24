# AGENTS.md

Cartful, a 3D fruit-merging game in Godot 4.7 (GDScript) (`application/config/name`; the repo keeps its working name, fruitmerge3d). The player drops fruits into an
open-topped box; two touching fruits of the same kind merge into the next fruit
up; the game ends when a fruit falls out of the cart.

## Running and checking

Godot is not on PATH. Use the console build so output is captured:

```
C:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe
```

(The folder name ends in `.exe`.) From the project root:

- Smoke test (runs the main scene headless for 120 frames, prints script errors):
  `<godot> --headless --path . --quit-after 120`
- After changing a fruit model, run these in order: regenerate the model,
  rebake the collision hulls, remake the low-poly shelf fruits (supermarket
  backdrop), then re-render the UI icons (windowed: it needs a real renderer)
  and `--import` so Godot picks up the pictures:
  `<godot> --headless --path . -s res://fruit/models/make_<fruit>.gd`
  `<godot> --headless --path . -s res://fruit/models/bake_hulls.gd`
  `<godot> --headless --path . -s res://fruit/models/make_lowpoly.gd`
  `<godot> --path . --quit-after 300 -s res://fruit/icons/make_icons.gd`
  The loading screen's picture is made from those icons, so remake it too
  (windowed), then `--import`:
  `<godot> --path . --quit-after 300 -s res://game/splash/make_splash.gd`
  Saving from a script drops the `uid="..."` from a model's first line. Put it
  back (if nothing else changed, `git checkout` the file) to keep diffs clean;
  the fruits reference their models by path, so nothing breaks meanwhile.
- Regenerate the sound effects after editing their generator, then
  `--import` (below) so Godot reimports the WAVs:
  `<godot> --headless --path . -s res://game/sounds/make_sounds.gd`
- The crowd sounds are cut from recordings in `game/sounds/source/`,
  kept in a folder with a `.gdignore` so Godot neither imports nor exports
  them: `polite_clap.ogg` (making a watermelon; the first 3 s, 1 s fade-out),
  `crowd_cheer.ogg` (two watermelons merging; 1–4.5 s, 1 s fade-out) and the game-over
  sound `crowd_disappointment.ogg` (whole, just converted). Re-cut them with
  ffmpeg (installed with winget; a shell opened before then needs its full
  path, under `%LOCALAPPDATA%\Microsoft\WinGet\Packages\Gyan.FFmpeg_*`), from
  `game/sounds`:
  `ffmpeg -t 3 -i source/freesound_community-clapping-slight-echo-102675.mp3 -af "afade=t=out:st=2:d=1" -c:a libvorbis -q:a 5 polite_clap.ogg`
  `ffmpeg -ss 1 -to 4.5 -i source/freesound_community-short-crowd-cheer-6713.mp3 -af "afade=t=out:st=2.5:d=1" -c:a libvorbis -q:a 5 crowd_cheer.ogg`
  `ffmpeg -i source/universfield-crowd-disappointment-reaction-352718.mp3 -c:a libvorbis -q:a 5 crowd_disappointment.ogg`
  The native track is `ghost_of_shepards_pie.ogg` with looping enabled in
  its import settings. To regenerate the separate web track from the same
  source, run this from `game/sounds`. The web file includes the game's
  −12 dB mix adjustment so phones can use their normal media volume.
  `ffmpeg -i source/geoffreyburch-the-ghost-of-shepardx27s-pie-glbml-112816.mp3 -map 0:a:0 -map_metadata -1 -af volume=-12dB -c:a libmp3lame -b:a 128k -ar 48000 ../../web/audio/music.mp3`
- A run that quits while the music plays (any `--quit-after` run) reports
  leaked instances and the music still in use: Godot doesn't free a playing
  sound at exit. It's harmless.

- Web build: the `Web` preset in `export_presets.cfg` (no thread support, so
  it runs on plain hosts such as itch.io; with S3TC and ETC2 variants
  for the fruit skins) exports to `.export/web/` (gitignored):
  `<godot> --headless --path . --export-release "Web" .export/web/index.html`
  The enabled `addons/cartful_export` export plugin copies `web/audio/music.mp3`
  beside `index.html`. Include both files at the root when zipping the export
  for itch.io. The custom shell requests the track on first input after the
  opening frame renders. For the editor's `tmp_js_export.html` preview only,
  the plugin and shell use `music.mp3.pck` because Godot's HTTP server rejects
  `.mp3` URLs. The file is still a standalone MP3. The Web preset excludes
  the native music from the PCK.
  Needs the 4.7.2 web export templates in
  `%APPDATA%\Godot\export_templates\4.7.2.stable\`. To try it, use the
  editor's Run in Browser button: the share sheet only works on a secure page
  (HTTPS or localhost). The page is `web/shell.html` (the preset's custom HTML
  shell), based on Godot's own `godot.html` from the 4.7.2 templates.
  The title is the store-style "Cartful: Fruit Merge Puzzle", put back
  once the engine starts (it renames the tab to the project name). The loading
  screen is the boot splash picture with a rounded rainbow progress bar under
  it. And a friendlier pink, rounded notice in the game's style shows when the
  browser lacks a feature, mainly WebGL2 (Godot 4 has no WebGL1 fallback),
  before the engine downloads.
- After adding a new `class_name` (or a new script/shader), rescan the project
  so the class is registered and `.uid` files are generated; until then,
  command-line runs fail with "Identifier not declared":
  `<godot> --headless --path . --import`

Automated checks live in `tests/`. Run the headless gameplay and replay tests
with `--headless --path . --fixed-fps 60 -s res://tests/<name>.gd`:
`fruit_picker`, `merge_score`, `orbit_zoom`, `overflow`, `pile_height`,
`recap_gif`, `recap_progress`, `spill`, and `touch_aim`.
To compare replay encoding, run `game/replay/capture_gif_palette.gd` windowed
with `--fixed-fps 60 --disable-vsync --resolution 640x360`, then run
`tests/recap_video_benchmark.gd` headless with FFmpeg on PATH. The benchmark
reports cold GIF, warm GIF (finalization only), and MP4 timings and sizes from
the same recorded pictures. Add `-BenchmarkReplay` to the Android runner for
a comparison using one completed mobile round.
Run `rendering.gd` and `restart.gd` with a windowed renderer at
`--fixed-fps 60`. Export fresh data packs for the `pc_pack.gd` and
`web_pack.gd` tests using `--headless --path . --export-pack "Windows Desktop" .export/pc.pck`
and `--headless --path . --export-pack "Web" .export/web.pck`, then run each
with `--headless --main-pack <pack path> -s <absolute test script path>`.
Run `pc_benchmark.gd` with the desktop pack, a windowed renderer,
`--fixed-fps 60 --disable-vsync --resolution 960x540` and an absolute screenshot
prefix after `--` if screenshots are wanted.

For Android Chrome, install an Android SDK with platform-tools and an emulator
image containing Chrome. Complete Chrome's first-run setup once on the test AVD.
Run `powershell -NoProfile -ExecutionPolicy Bypass -File tests/android_web.ps1`
from the project root. The runner uses a connected emulator, a dedicated
workspace `Cartful_Test` AVD when present, or the only installed AVD. Pass
`-Avd <name>` or `-Serial emulator-5554` to select
one explicitly, and `-ShowEmulator -KeepEmulator` when setting up a new AVD.
It exports the `Android Web Tests` preset, serves it over an ADB-reversed
localhost port, and drives Chrome touch events over DevTools. The test-only
probe checks mobile layout, help, aiming, drops, orbit, pinch zoom, merging,
replay encoding, music and restart. It places matching fruits together and
one physical fruit outside the cart to exercise collisions and overflow
without depending on a random drop sequence. Regular Web exports
exclude the probe, which the Web pack test also checks. Reports and screenshots
are under `.export/android-web/runs/`. Use `-SkipExport` for retries against
the existing test export.

To check visuals, run windowed with a throwaway
`SceneTree` script that loads `res://game/game.tscn`, waits some frames, optionally
moves the camera, and saves `root.get_viewport().get_texture().get_image()`
as a PNG: `<godot> --path . --resolution 1280x720 --quit-after 400 -s <script>`.
Always pass `--quit-after` so a script error can't leave the run hanging.

The VS Code launch config uses the godot-tools extension (`.vscode/`,
gitignored).

Engine settings that matter (`project.godot`): Jolt Physics with
`penetration_slop=0.002`, GL Compatibility renderer. Main scene is `game/game.tscn`.

## Layout

| Path | What it is |
|---|---|
| `game/game.tscn` | Main scene: instances the level and cursor, lights, camera, and the game nodes below. Cross-node references are `@export` NodePaths set here. |
| `level/cart/level.tscn`, `level/cart/play_field.gd`, `level/cart/cart_side.gdshader`, `level/cart/cart_frame.gdshader`, `level/cart/cart_fade.gdshaderinc`, `level/cart/cart_floor.gdshader`, `level/cart/cart_wire_shadows.gdshaderinc` | `PlayField` (`@tool`, StaticBody3D): the box, dressed as a folding shopping cart. `half_width = 0.8` at the top, `bottom_half_width = 0.75` at the floor (a slight taper; the walls' collision slabs lean to match), `height = 2.0`. The scene keeps only the collision shapes (each wall slab topped by a round, frictionless capsule in the child body `Rim`, so fruit can't rest on top of the walls; `_build_cart()` also adds capsules along the handle's tubes to `Rim`); the visible cart (opaque light grey fabric bag; a black frame of corner posts and top and bottom rims, always drawn, on black wheels `ground_clearance` below the floor: twin casters at the front, big wheels set back at the handle end; a black wire grid strung on the frame outside each side, with a diagonal on the two sides next to `handle_side` that carries on past the top as the slanted U-shaped handle, behind the cart at the start). For a sense of scale the fabric shows fake shadows of the wires outside it, and the floor (opaque, `cart_floor.gdshader`, so the drop shadow lands on it) shows those of a matching grid under it, though there are no wires there; both get them from `cart_wire_shadows.gdshaderinc`, set by `_set_wire_shadows()` from the numbers that place the wires (`GRID_COLUMNS`, `GRID_ROWS`, `WIRE`, `TUBE`) is rebuilt in code by `_build_cart()` and not saved into the scene. Each side (fabric, grid wires) uses `cart_side.gdshader`, and the top rim and corner posts `cart_frame.gdshader`, both fading through `cart_fade.gdshaderinc`: `_process` fades a side out over `side_fade_time` while the game camera is outside it (so it would hide the fruit), the fabric in one half of the fade and the wires in the other so the wires linger, and back in after over the quicker `side_fade_in_time` (each game starts with the whole cart solid for `start_hold_time`, then the sides in the way fade out, so the player sees it is a cart); its top rim (and a corner post, once both its sides are in the way, and the handle, with the handle side) only drops to `FRAME_HIDDEN_ALPHA` (0.2); other cameras (the recap's, the editor's) just hide sides they are outside. The shader tells the game camera apart by the position `_process` passes it, so PlayField processes after the cameras (`process_priority`). |
| `level/store/supermarket.gd`, `level/store/store_floor.gdshader`, `level/store/store_room.gdshader`, `level/store/ceiling_lights.gdshaderinc` | The supermarket backdrop, built in code at startup around the PlayField; purely visual (no collision). **Room:** floor (just under the cart's wheels), walls and ceiling, all unshaded so the scene's two lights don't touch them; the floor fakes blurred reflections of the ceiling's light panels, whose layout both shaders share through `ceiling_lights.gdshaderinc`. **Shelves:** a ring of shelf units, one department per side (fruits, bakery, vegetables, drinks) with a hanging `Label3D` sign sized to its text; plain glowing fridges along the walls. Products are a few chunky primitives each (the fruit shelves use low-poly copies of the game's bigger fruits, `fruit/models/<name>_lowpoly.tres`), one row deep, in blocks of identical items; what goes on which shelf is set by `SHELF_KINDS`, `VEGETABLE_SHELVES` and `FRUIT_SHELVES`. Everything is big, chunky and well spaced (`GAP`) so it doesn't alias. Parts are gathered by `_part()` and drawn as one MultiMesh per shape/material; layout seeded by `layout_seed`. |
| `cursor/cursor.gd` (+ `cursor.tscn`) | The drop line: follows the mouse, shows a see-through ghost of the next fruit, casts a fake drop shadow (`drop_shadow.gdshader`), drops on left click or Space (touch: a finger drags the line by as much as it moves, measured at the waiting fruit's height, `_touch_plane_y()`; touching down doesn't move it, and lifting drops) with a cooldown. `next_fruit` is the one on the line; `upcoming` is the queue after it (`upcoming_count` fruits, each picked when it joins). Emits `upcoming_changed(fruits, advanced)`. `match_preview()` and `place_flying_ghost()` let the queue panel fly the ghost from the first slot to the line. |
| `fruit/fruit.gd`, `Fruit.tscn` | `Fruit` (RigidBody3D): sizing, merging, landing detection, floor clamp, hull helpers. |
| `fruit/data/fruit_data.gd`, `fruit/data/<name>.tres` | `FruitData`: name, color, size (relative volume), mass, mesh, baked hull. |
| `fruit/data/fruit_catalog.gd`, `fruit/data/fruit_catalog.tres` | `FruitCatalog`: the single ordered list, smallest to largest (blueberry → watermelon, 11 fruits). Accessed as `Fruit.CATALOG`. |
| `fruit/fruit_picker.gd` | `FruitPicker` draws from a shuffled bag for each drop interval. |
| `fruit/model_warmup.gd` | Prepares opening fruit first, signals the web splash after the first draw, then draws one later fruit and its ghost per frame under the floor. |
| `fruit/models/make_*.gd` | Procedural mesh generators (SceneTree scripts) writing `fruit/models/<name>.tres`. Models are 1 unit across, centered, stem up, vertex-colored. |
| `fruit/models/bake_hulls.gd` | Writes `fruit/models/<name>_hull.tres` for every catalog fruit with a mesh. |
| `fruit/models/make_lowpoly.gd` | Writes `fruit/models/<name>_lowpoly.tres` (about 400 triangles, decimated with `ImporterMesh.generate_lods`) for every catalog fruit with a mesh, for the supermarket's fruit shelves. Per-part tweaks (`PART_TRIANGLES`, `PART_GROW`, `BANDED_PARTS`) keep the pineapple readable; two-sided parts get baked back faces, since the shelves draw with a one-sided material. |
| `game/splash/make_splash.gd` | Renders an overflowing cart in the supermarket without department signs and writes `game/splash/splash.png` (720×360). "Cartful" and the two-line tagline "Merge the fruits. Mind the cart." use `FruityText` lettering. The boot splash (`application/boot_splash/*`) displays at native size on gray. The web export also uses it as its loading screen. Run windowed, then run `--import`. |
| `fruit/icons/make_icons.gd` | Writes `fruit/icons/<name>.png` (128 px, transparent) for every catalog fruit with a mesh: the model lit like the next-fruit panel, for the merge chain; the dragonfruit and pineapple stand up and the coconut tips its eyes to the camera. Run windowed. |
| `game/overflow_detector.gd` | `OverflowDetector`: emits `overflowed` once a fruit falls out of the cart (outside the walls below their top, or below the floor). A pile above the walls is allowed. |
| `game/ui/game_over.gd` | Stops the cursor, dims the screen and pops up one centred column: Game over!, the high-score result, the recap photo (its caption gives the score; without a photo a score line shows instead), the encoding status, a smaller download button, the share buttons (they act on the photo), then Play again. Nothing moves as things appear: the photo sits in a fixed-size placeholder Control (so it can pop in with scale and rotation), and the `RecapShare` is in the column from the start, invisible with its buttons disabled, until `setup()` hands it the replay maker. The layout keeps the actions near the lower thumb zone on narrow portrait screens, fits the photo independently to preserve touch targets, and puts the actions beside the photo on short landscape screens (`_fit_card()`, `MIN_SCREEN_MARGIN`). Only that button reloads the scene (other keys and clicks do nothing); it stays disabled for `restart_delay` (1 s) and never takes keyboard focus, so a stray click or Space can't restart before the player has had a chance to share. Uses the merge counter for the final score and watermelon tally. Plays a disappointed crowd (`crowd_disappointment.ogg`) as it pops up. |
| `game/ui/high_score.gd` | Stores the best completed round in `user://high_score.cfg` and retains the value across Play again. A strictly higher score shows "New High Score! N Fruits Merged" at game over; otherwise it shows "You merged N fruits. High score is B". |
| `game/replay/recap_recorder.gd` | `RecapRecorder`: on each drop (`Cursor.fruit_dropped`) and merge (`Fruit.merged`), renders a 200 px picture from its own fixed camera into an off-screen SubViewport (`UPDATE_ONCE`) and keeps it in `frames`; halves the frames and the recording rate when `max_frames` is reached. `GameOver` calls `finish()` and loops the pictures in a photo under its title. |
| `game/replay/gif_maker.gd`, `game/replay/gif_encoder.gd` | `GifMaker` draws the GIF's frame to look like the recap photo on the game-over screen (cream paper, "12 merges!" caption; `PAPER_COLOR` and `caption()` are shared with `GameOver`; off-screen SubViewport), then on a `Thread` blits the recap pictures into it and runs `GifEncoder` (pure-GDScript GIF89a: median-cut 256-colour palette, changed-rows-only frames, LZW). Without threads (web exports built without them: `use_thread`) it encodes in slices across frames instead (`GifEncoder.slice_usec`; `encode()` is then awaited). Cancels the work in `_exit_tree`. Prefers MP4 at game over when available and falls back to the GIF encoder. `replay_bytes()`, `replay_extension()` and `replay_progress()` expose the result. |
| `game/replay/video_encoder.gd`, `game/replay/web_video.gd` | H.264 MP4 encoding from the same pictures and delays. Web uses WebCodecs with an AVC MP4 muxer and runtime capability detection; native uses FFmpeg on PATH on a worker thread. |
| `game/replay/recap_share.gd` | `RecapShare`: The primary share row under the recap photo has X / Bluesky / Reddit buttons, and a smaller outlined Save replay button (native file dialog) placed above the share row (Bluesky and Reddit show their logos, `game/ui/icons/*.svg`, from Simple Icons, CC0, with the UI outline added). Sharing saves to Pictures/<project name>/, copies the file to the clipboard (Windows: `Set-Clipboard -LiteralPath` via powershell.exe, on a thread; elsewhere it shows the file in the file manager) and opens the site's compose page with text, so the player pastes the replay with Ctrl+V (share links can't carry files). Buttons take no keyboard focus (`FruityText.make_button()`). Built in `_ready`; `setup()` gives it a `GifMaker`. A standalone progress bar uses a fixed slot shared with the status label. Share and download buttons are clickable during encoding and show a short "Almost finished!" pop-up. File actions proceed when the replay is ready. **Web build** (`RecapShare.is_web()`): Download replay downloads the replay; a prominent golden Share replay button (only where the browser can share files) opens the share sheet with the replay attached, the message and `GAME_URL`. Phones (`is_phone()`, from the `web_android` / `web_ios` feature tags) with a share sheet get just those two, as it lists the sites' apps; elsewhere X and Bluesky stay (Reddit is left out of the web build: no file to paste, and a bare link reads as self-promotion), and download the replay (every click, so the browser's downloads pop-up shows it to drag from), say so, then open the site's compose page with the message and link after `SITE_OPEN_DELAY`, for the player to drag the download in (browsers can't copy GIFs and videos to the clipboard). JavaScriptBridge.eval returns JavaScript booleans as 1 / 0, not `true` / `false`. |
| `game/sounds/fruit_sounds.gd` | `FruitSounds`: bubble "bloop" on drop (`Cursor.fruit_dropped`) and "pop" on merge (`Fruit.merged`), preloaded from `game/sounds/*.wav` (rising sine chirps synthesised ahead of time by `game/sounds/make_sounds.gd`; making them at startup cost ~20 ms per restart). Merge pitch follows a pentatonic scale by the resulting fruit's catalog index; a small pool of `AudioStreamPlayer`s lets sounds overlap. A merge that makes a watermelon also plays polite applause (`polite_clap.ogg`), and two watermelons merging (`merged` with a null result) a crowd cheer (`crowd_cheer.ogg`); both cut with ffmpeg, see Running and checking. |
| `game/confetti.gd` | A big burst of confetti when two watermelons merge and vanish (`Fruit.cleared`): a blast from where they met and a shower over the cart. `CPUParticles3D` (GPU particles are limited in the Compatibility renderer) of unshaded billboard cards that spin, float down and shrink away (no transparency needed); warms up its material under the floor at startup. |
| `game/sounds/music.gd` | A native autoload loops the OGG across Play again. On web, `web/shell.html` keeps one streaming HTML audio player across rounds. |
| `game/ui/fruity_text.gd` | `FruityText`: all UI text. RichTextLabels with each letter in a fruit colour, rounded bold system font, dark outline. Use `FruityText.make()` / `set_text()` for new UI text, and `FruityText.make_button()` for buttons (chunky, rounded, no keyboard focus), `make_icon_button()` for icon-only ones (white SVG icons with the dark outline drawn in, a tooltip naming them). |
| `game/ui/next_fruit_panel.gd` | Top-right UI panel: queue of `Cursor.upcoming`, a column, or on phones (`RecapShare.is_phone()`) a row of smaller slots (`phone_slot_size`) so it doesn't cover the cart, with rotating models on native desktop and icons elsewhere. After a drop the ghost takes the first preview’s pose and flies to the line while the queue slides up or left. |
| `game/ui/merge_counter.gd` | The top-left score counts one point per `Fruit.merged` event, including watermelon clears. Overflow freezes the score. Bag progression still follows drops. |
| `game/ui/help_screen.gd` | A round orange ? button in the bottom-left corner opens a help screen (how to play, the merge chain, the controls as mouse and key icons, and as touch gestures where there is a touch screen; phones get only the gestures); it pauses the game (`get_tree().paused`; the help and the music run `PROCESS_MODE_ALWAYS`) and closes with Got it! (focused while open, so Space / Enter press it), the ? button, Esc or a click outside it (not the wheel). The button goes once the game ends. |
| `game/ui/fullscreen_button.gd` | `FullscreenButton`: desktop builds and standalone web pages with browser fullscreen support, a round blue button in the bottom-right corner that toggles full screen (`DisplayServer.window_set_mode`) and shows whether it is (polled, as the back gesture also leaves it). Above the game-over screen (`layer` 2) and working while the help pauses the game. Icons `game/ui/icons/fullscreen*.svg`, imported at 3× for dense screens. Headless Edge never answers a full-screen request, so test in a visible browser. |
| `game/ui/merge_chain.gd` | `MergeChain` (HBoxContainer): each fruit's icon (`fruit/icons/`) from smallest to largest with a chevron to the next, icons growing by a constant factor along the chain (`smallest_icon`–`largest_icon` px). Shown on the help screen. |
| `game/ui/input_icons.gd` | `InputIcons`: key caps (`key()`, `keys()`; "left"/"up"/... draw arrows) and a mouse with the button, wheel or motion in use picked out (`mouse(Mouse.…)`), drawn in code, for the help screen's controls. |
| `game/debug_tools.gd` | Debug-build-only shortcuts (the node frees itself in release builds), read as raw physical keys: F1 toggles a free-fly camera (WASD, E/Q up/down, Shift faster, right-drag or arrows to look; pauses the orbit camera and the cursor), F2 ends the game now via `OverflowDetector.force_overflow()`, holding F3 keeps dropping fruits from the queue at the drop line, `burst_interval` apart, ignoring the drop cooldown (`Cursor.spawn_fruit(true)`); number keys drop a chosen fruit at the line without touching the queue or cooldown (`Cursor.drop()`): 1 = blueberry, 2 = strawberry and so on, 0 = honeydew, Shift+0 = watermelon (`-` and `=` zoom the camera). |
| `game/ui/display_scale.gd` | Autoload `DisplayScale`. Web build only: sets the root window's `content_scale_factor` to the screen's pixel density (the canvas has every device pixel, so on a 3× phone the UI was a third of its size), and above a density of 2 renders the 3D at fewer pixels (`scaling_3d_scale`) to spare phone GPUs. Layout code should use `get_visible_rect()` sizes, which are in these scaled units. |
| `camera/orbit_camera.gd` | Right-drag orbit (two-finger drag on touch), wheel zoom (pinch); keeps its angle and zoom across Play again (static, like the music) (`lock_controls()` stops both for good; `GameOver` calls it, and the help screen pauses the camera); auto-fits to the PlayField and `fit_above` over it (room for the fruit on the drop line). |

UI and helper nodes build their contents in code (`_build()`), not in scenes.
Don't put a Control whose scale/rotation you animate inside a Container: the
container resets both when it lays the control out.

## How things fit together

- **Finding the box:** scripts call `PlayField.find(get_tree())` (group
  `play_field`, joined in `_enter_tree` so it's available in everyone's
  `_ready`). Use `world_floor_y()`, `world_ground_y()` (where the wheels
  stand), `height`, `half_width`, `half_width_at(y)` (the box tapers),
  `clamp_inside()` rather than hard-coding dimensions.
- **PlayField is the single source of truth for the box.** `_expected_layout()`
  drives both the layout and an editor configuration warning. Resize via
  `half_width` / `bottom_half_width` / `height` / `floor_y`; never move
  wall/floor nodes directly. The bottom must stay wider than the largest
  fruit (watermelon, ~1.35 across) or it can't reach the floor.
- **Fruit size:** `diameter = Fruit.BASE_DIAMETER * cbrt(data.size)`.
  Size is volume relative to a blueberry (1.0) and includes adjustments for
  dragonfruit spikes and the pineapple crown. Mass is tuned separately. Keep the
  heaviest within ~32× the lightest or Jolt lets heavy fruits swallow light ones.
  Adjust individual sizes in `fruit/data/<name>.tres` or scale all diameters with `BASE_DIAMETER`.
- **Scaling:** never scale the RigidBody; `apply_fruit_data()` scales the
  MeshInstance3D and CollisionShape3D children.
- **Collision:** fruits with a mesh collide using its convex hull
  (`FruitData.hull`, baked). Without a baked hull it's computed on first use and
  stalls the game 0.1–0.4 s, so always rebake and link the hull in the fruit's
  `.tres`. Fruits without a mesh fall back to a colored sphere.
- **Merging:** `body_entered` → `_try_merge` sets `merging` on both fruits so
  only one merge happens, then `_merge_with` is deferred. The hull sits slightly
  inside the visible model, so on falling asleep a fruit also checks for a
  same-kind neighbor within `NEAR_TOUCH`. Two of the largest fruit vanish
  (`merged` with a null result, then `cleared(at)`).
  Fruits with `merging == true` must be ignored by any code counting fruits.
- **Landing:** `Fruit.landed` becomes true on first contact with another fruit
  or the floor (not walls), emitting `touched_down` (the cursor's
  drop shadow follows a falling fruit until then); merged fruits start landed.
- **Floor:** floor collision is raised by `FLOOR_COLLISION_RAISE` (just over the
  Jolt slop) and `Fruit._integrate_forces` hard-clamps fruits above the floor,
  except shallow fast impacts so bounces still work. Outside the walls it clamps
  to the store floor (`world_ground_y()`) instead, so spilled fruit falls. Change these together.
- **Upright drops:** models lie on their side, long way along +X. Fruits with `FruitData.drop_upright` (dragonfruit, pineapple) are dropped, queued and ghosted standing on end (`Fruit.drop_tilt_for()` / `drop_basis_for()`); fruits made by merging still appear lying down. The drop line's wall limit and the drop shadows use `Fruit.drop_half_width_for()`, the fruit's sideways reach as dropped, so upright fruits can go closer to the walls.
- **Picking:** each cursor owns a fresh `FruitPicker`. Each row of `BAGS` lists
  copy counts in catalog order. Row totals set the unlock thresholds (4, 8, 17,
  33, 56, 86 and 117 drops). Preview slots consume draws in order. The final
  bag reshuffles every 32 drops. Watermelons only come from merges.
- **Controls:** keyboard controls are input actions in `project.godot`
  (`cursor_*` WASD, `drop_fruit` Space, `camera_zoom_*` +/-, `camera_rotate_*`
  arrow keys), using physical keycodes. The mouse uses raw events. The cursor jumps to the mouse
  only on mouse motion, so keyboard positioning isn't overridden.
  Touch (phones): one finger slides the line (relative, not to where it touches) and lifting it drops (`Cursor`);
  two fingers turn the camera and pinching zooms (`OrbitCamera`), and a second
  finger cancels the drop. Both handle `InputEventScreenTouch` / `ScreenDrag`
  and ignore the mouse events Godot also makes from the first finger
  (`device == InputEvent.DEVICE_ID_EMULATION`); touches on the UI never reach
  them. Browsers send mouse events of their own for a finger too (device 32),
  so `Cursor` also ignores the mouse while a finger is down and for
  `TOUCH_MOUSE_GUARD_MSEC` after. Each clears its fingers on `NOTIFICATION_UNPAUSED`, as lifts during the
  help screen's pause go unseen.
- **See-through materials:** use `Fruit.see_through_materials(mesh)` (cached)
  for ghosts; `model_warmup.gd` pre-draws those too, so new material variants
  should be warmed up there as well.

## Conventions

- Tabs for indentation, typed GDScript (`:=`, typed returns, `class_name` for
  shared types).
- Comments are plain English `##` doc comments explaining *why* and the
  constraints behind a number (often what broke in testing). Apart from the
  doc comment on an `@export` setting (it is the Inspector tooltip), don't write
  comments that only say what the code does. Keep that style when changing
  tuned values.
- Commit `.uid` files Godot generates alongside scripts/shaders.
- Commit messages: short imperative sentence describing the player-visible
  effect ("Don't count grazing a wall as landing"), no prefixes, optional body.
