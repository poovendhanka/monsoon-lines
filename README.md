# Monsoon Lines

**Monsoon Lines** is an offline, deterministic, portrait-first simultaneous-turn strategy game about sculpting terraced valleys, guiding monsoon runoff into your paddy fields, and outmaneuvering your rival before erosion and collapsing bunds reshape the board.

Built with **Godot 4.8** (`GL Compatibility` renderer) for **Android** (`minSdk 24`, `targetSdk 36`, `arm64-v8a` + `armeabi-v7a`, portrait-locked, **zero network permissions**).

---

## Game Rules Overview

- **Grid & Symmetry:** 8×10 survey map (80 tiles, `idx = r * 8 + c`), integer height `0..4`, integer water `>= 0`. Tile types: `SOIL`, `ROCK`, and `FIELD`. Maps use 180° rotational symmetry; Player 1 (`◇` Terracotta, South) and Player 2 (`○` Indigo, North) each own 4 fields.
- **Actions:** Each round, both players secretly queue `3` actions (`DIG -1` or `RAISE +1`) on `SOIL` tiles (max `1` action per player per tile per round). Rocks and fields are immutable.
- **Simultaneous Resolution Order:**
  1. **Apply actions:** Sum both players' deltas (`-2..+2`), clamp height to `0..4`. `DIG + RAISE` cancels (`delta == 0`).
  2. **Monsoon rain:** Apply the current visible rain packet (`rain_queue[0]`) and keep 3 upcoming rounds visible.
  3. **Discrete water flow (`FlowSolver`):** Surface `S = height + water`. Repeatedly move `1` water unit from the highest-surface tile with `water >= 1` to its lowest orthogonal neighbor whenever `S[i] - S[n] >= 2` (using round-alternating mirror parity for tie-breaks; outflow tiles drain to a virtual sea surface of `0`).
  4. **Erosion:** Any `SOIL` tile with `outflow_count >= 3` loses `1` height permanently (floor `0`). Fields never erode.
  5. **Bund break:** A raised soil tile (`height > base_height`) adjacent to water `>= 3` gains `+1` bund pressure; at `2` consecutive rounds under pressure, it collapses by `-2` height (floor `0`). Raising does not clear existing pressure.
  6. **Field resolution:**
     - `water == 0`: `crop_stage` drops by `1` (floor `0`).
     - `water in 1..2`: consumes `1` water, `crop_stage += 1` (at `3`, scores `+1` harvest and resets to `0`).
     - `water >= 3`: floods — `crop_stage` resets to `0` and water is **not** consumed.
  7. **Victory:** Checked end-of-round only. First to `8` harvests wins, or match ends after round `15`. Tie-break cascade: exact harvests → total active `crop_stage` → watered own fields (`1..2`) → draw.

---

## Architecture

```text
data/
  balance.json              # Canonical rule & physics parameters
  ai_profiles.json          # Easy & Hard AI search knobs and weights
  maps/                     # 180°-symmetric valleys (twin_terraces, split_gorge, monsoon_bowl)
  tutorials/                # 4 interactive onboarding puzzles (01..04)

src/
  sim/                      # Pure headless deterministic simulation (no Node/UI deps)
    simulation.gd           # Action validation, round pipeline, preview, victory checks
    flow_solver.gd          # Parity-fair discrete water solver & outflow tracking
    game_state.gd           # Compact PackedArray state, cloning, serialization, hashing
    map_definition.gd       # Static terrain & rain schedule factory
    rain_generator.gd       # Seeded 180°-symmetric storm packet generator
    balance_config.gd       # Typed config parsed from data/balance.json
    ascii_renderer.gd       # Text-mode board dump for CLI & tests
  data/
    data_loader.gd          # JSON loaders for balance & maps
    map_validator.gd        # 8×10, field count, height, and 180° symmetry checks
    tutorial_loader.gd      # Tutorial loading, presets & win-condition evaluator
  ai/                       # Pure RefCounted, WorkerThreadPool-safe zero-cheat AI
    ai_player.gd            # Entry point: AIPlayer.choose_actions(...)
    ai_easy.gd / ai_hard.gd # Easy heuristic & Hard maximin beam search
    board_evaluator.gd      # Symmetric heuristic board evaluation
    candidate_generator.gd  # Legal move generation & R+3-blind search cloning
    ai_profile.gd           # Typed AI config loaded from data/ai_profiles.json
  view/                     # Hand-drawn survey-map rendering & animation
    palette.gd              # CVD-safe terracotta/indigo/vellum tokens & StyleBoxes
    contour_renderer.gd     # Marching-style elevation contours & hatching
    board_view.gd           # Interactive 8×10 board, overlays, hints & gestures
    playback_animator.gd    # Step-by-step round replay synchronized with SFX
    tile_shader.gdshader    # Subtle parchment grain & terrain shading
  ui/
    components/             # MapThumbnail, RainRibbon, TileActionPopover, UIWidgets
    screens/                # Title, Setup, Gameplay, HandoverCurtain, Result, Rules, Settings
  app/
    app_root.tscn/.gd       # Scene root, safe-area insets, pause masking, audio/AI wiring
    match_controller.gd     # Turn state machine, Pass & Play, Solo AI, tutorials, undo/draft
  save/
    save_manager.gd         # Atomic save/load with backup recovery for corrupt/old schemas
  audio/
    audio_manager.gd        # Pooled procedural foley SFX & rain bed crossfading

assets/
  audio/                    # 13 generated mono 22050 Hz WAV foley & ambience assets
  icons/                    # Procedural launcher, adaptive fg/bg & monochrome PNG icons

tests/                      # Headless SceneTree suite (excluded from exported APK)
  run_tests.gd              # Zero-dependency test runner
  unit/                     # Actions, flow, erosion/bund, victory, map symmetry
  ai/                       # Symmetry, zero-cheat, WorkerThreadPool safety, strength, perf
  tutorials/                # Golden vs wrong solutions across all 4 tutorials
  ui/                       # SaveManager, MatchController, handover, AI & tutorial wiring

tools/                      # Dev/QA scripts (excluded from exported APK)
  cli_play.gd               # Interactive ASCII playtest harness
  balance_soak.gd           # Multi-map AI vs AI balance & perf soak runner (CSV export)
  generate_audio.py         # Procedural SFX/ambience generator (stdlib only)
  generate_icon.py          # Procedural Pillow app icon generator
  cvd_check.py              # Machado (2009) CVD & grayscale screenshot sheet generator
```

---

## Developer Workflows

Replace `/home/antigravity/.local/bin/godot` with `godot` if it is already on your `PATH`.

### First-Time Import & Full Test Suite

```bash
godot --headless --path . --import
godot --headless --path . -s tests/run_tests.gd
```

Filter by suite directory or test substring:

```bash
godot --headless --path . -s tests/run_tests.gd -- --dir=tests/unit
godot --headless --path . -s tests/run_tests.gd -- --dir=tests/ai
godot --headless --path . -s tests/run_tests.gd -- --dir=tests/tutorials
godot --headless --path . -s tests/run_tests.gd -- --dir=tests/ui
godot --headless --path . -s tests/run_tests.gd -- --filter=test_flow
```

### Interactive CLI Playtest

```bash
godot --headless --path . -s tools/cli_play.gd -- --map=twin_terraces --seed=42
godot --headless --path . -s tools/cli_play.gd -- --map=split_gorge --seed=42 --auto-rounds=3
```

Commands inside the prompt: `dig <r> <c>`, `raise <r> <c>`, `undo`, `preview`, `submit`, `auto`, `show`, `quit`.

### Balance & AI Soak

```bash
godot --headless --path . -s tools/balance_soak.gd -- --games=100 --map=all --matchup=all --csv=user://soak.csv
godot --headless --path . -s tools/balance_soak.gd -- --games=20 --map=twin_terraces --matchup=he --budget-ms=1500
```

Supported flags: `--games=N`, `--map=<id|all>`, `--matchup=<all|hh|he|er>`, `--csv=<path>`, `--seed=<int>`, `--budget-ms=<int>`.

### Regenerating Procedural Assets & CVD QA

```bash
python3 tools/generate_audio.py       # Rebuilds assets/audio/*.wav (stdlib only)
python3 tools/generate_icon.py        # Rebuilds assets/icons/*.png (requires Pillow)
python3 tools/cvd_check.py shot.png --out-dir out/   # Machado 2009 2×2 CVD sheet
```

After regenerating audio or icons, run `godot --headless --path . --import` so `.import` caches stay current.

---

## Android Build & Export

### Toolchain

- **Godot:** `4.8-stable` + matching `4.8.stable` export templates
- **Java:** OpenJDK 17 (`/usr/lib/jvm/java-17-openjdk-amd64`)
- **Android SDK:** `platforms/android-36`, `build-tools/36.1.0` (export) and `build-tools/36.0.0` (`aapt2` / `apksigner`)
- **Texture compression:** `rendering/textures/vram_compression/import_etc2_astc=true` (set in `project.godot`)

### Headless Debug APK Export

`export_presets.cfg` uses Godot's prebuilt template (`gradle_build/use_gradle_build=false`), which targets API 36 (`minSdk=24`, `targetSdk=36`), bundles `arm64-v8a` + `armeabi-v7a`, locks portrait orientation, sets `allowBackup=false`, requests **zero permissions**, includes `*.json`, and excludes `tests/*` and `tools/*`.

```bash
mkdir -p build
godot --headless --path . --import
godot --headless --path . --export-debug "Android" build/monsoon-lines-debug.apk
```

### Static Verification

```bash
ls -lh build/monsoon-lines-debug.apk
/opt/android-sdk/build-tools/36.0.0/apksigner verify --verbose build/monsoon-lines-debug.apk
/opt/android-sdk/build-tools/36.0.0/aapt2 dump badging build/monsoon-lines-debug.apk
/opt/android-sdk/build-tools/36.0.0/aapt2 dump permissions build/monsoon-lines-debug.apk
android --sdk=/opt/android-sdk analyze build/monsoon-lines-debug.apk
```

### Release Signing & Play Store AAB

Never commit release keystores or passwords (`.gitignore` excludes `*.keystore`, `*.jks`, and `export_credentials.cfg`). Supply release credentials via environment variables during CI or local release exports:

```bash
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=/path/to/monsoon-release.jks
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=monsoon_release
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD='...'

godot --headless --path . --export-release "Android" build/monsoon-lines-release.apk
```

To publish a **Google Play App Bundle (`.aab`)** later, install the Android Build Template in Godot (`Project → Install Android Build Template...`), switch `gradle_build/use_gradle_build=true` and `gradle_build/export_format=1` (AAB) in `export_presets.cfg`, and export with the same release environment variables.

---

## Installing & Running on a Physical Android Device

This container environment has no `/dev/kvm` hardware virtualization, so interactive runtime QA is intended on a physical device via USB debugging using the `android` CLI (or `adb`):

```bash
# Install without launching
android --sdk=/opt/android-sdk install build/monsoon-lines-debug.apk

# Deploy and launch the portrait activity
android --sdk=/opt/android-sdk run \
  --activity=com.godot.game.GodotAppLauncher \
  build/monsoon-lines-debug.apk
```

*(Pass `--device=<serial>` if multiple devices are attached.)*

### Manual Device QA Checklist

- [ ] **Offline boot:** Enable Airplane Mode before launching; Title Screen renders immediately with zero permission prompts or network errors.
- [ ] **Portrait lock & safe areas:** Rotate phone freely (stays portrait); check notch/punch-hole and bottom gesture bar insets on both `16:9` and tall `20:9` displays.
- [ ] **Icon & launcher:** Verify adaptive icon framing across circle/squircle launchers and themed monochrome icon on Android 13+.
- [ ] **Touch targets & popover:** Tap edge tiles (`A0`, `H9`, row `0`), verify `TileActionPopover` stays within the board band and never occludes the Rain Ribbon.
- [ ] **Pass & Play privacy:** Lock in Player 1's turn, background the app mid-turn (`Home` / `Recents`), resume, and confirm the Handover Seal Curtain masks secret draft actions.
- [ ] **Solo AI responsiveness:** Play a full match against both `Easy` and `Hard` AI; confirm main UI/animations stay responsive while AI computes off-thread.
- [ ] **Playback & audio:** Toggle SFX and Ambience in Settings; verify water trickle, erosion carve, bund stress/break, harvest chime, and rain bed crossfade without clipping.
- [ ] **Tutorials 1–4:** Complete all 4 tutorial puzzles from Title → Tutorials, checking golden Hint frames and round counters (`R 01/1`, `R 01/2`).
- [ ] **Save/resume persistence:** Force-close mid-match, relaunch, confirm `Resume` restores the exact round, board heights, water, and draft state.
- [ ] **Visual readability:** Inspect wet/flooded tiles, cracked bunds (`1/2`), P1 (`◇` terracotta) vs P2 (`○` indigo) markers at low screen brightness.
