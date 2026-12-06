# STAGE 5C SHARED INTERFACE CONTRACT (`INTERFACE_CONTRACT_5C.md`)
All 8 parallel agents MUST adhere strictly to these exact symbol names, JSON keys, atlas filenames, and physics/timing invariants so all outputs merge with zero conflicts.

## 1. Five Core Defects Being Permanently Fixed +50% Polish
1. **Issue A — Fixed-Beat 6-Hit Normal Combo Rhythm (Zero Mash-Speed Acceleration)**:
   - Decouple **Input Pre-Buffer** from **Earliest Chain Commit Tick**:
     - `chain_buffer_window = [max(3, hit_frame - 2), frames]` stores `queued_normal_slot`.
     - `min_chain_commit_tick = hit_frame + 8` (on hit) / `hit_frame + 10` (on whiff).
     - Pressing `J` rapidly NEVER aborts `砍N` early! Each normal beat takes **15–18 ticks (`0.25s–0.30s`)**; full 6-hit string (`砍1 -> 砍2 -> 砍3 -> 砍4 -> 砍5 -> 砍6`) takes `>= 84` ticks (`1.40s`).
     - Special/Super/Dash/Jump cancels (`U/SU/WU/SJ/WJ/I/WI/SI/L/K`) STILL open at `hit_frame + 2` on hit for crisp BVN cancel freedom.
   - All 5 forms (`fy`, `fy2`, `lg`, `lg2`, `lg3`) have full 6-beat normals (`砍1..砍6`) + dedicated `link` sheets (`0` missing!).

2. **Issue B — Deliberate Readable Skill & VFX Pacing (Zero Blink-and-Miss Skills)**:
   - **Three-Stage Choreography**:
     - **Normal Specials (`U/SU/WU/SJ/WJ`)**: `16–22` ticks windup with `E-vfx-fy-cast-sigil` / `E-vfx-lg-cast-draconic-aura` beneath caster; `U` `bolt_speed = 20.0` (`~0.70s` screen transit).
     - **100-Qi Supers (`I`, `WI`, `KI`)**: `28`-tick (`0.47s`) BVN Tactical Time-Stop (`65%` BlackBackView dim + diagonal slash + Killer-Move Banner).
     - **300-Qi Ultimates (`SI`)**: `46`-tick (`0.77s`) Full BVN Cinema Time-Stop (`84%` BlackBackView dim + `1.04x` camera focus + `E-cutin-fy-hq` / `E-cutin-lg-hq` banner).
   - **Multi-Beat Active VFX (`4..5` ticks per `512x512` cell = `48..108` active ticks + `24..28` aftermath ticks)**:
     - `fy.si` (`万我大手印`): `[28, 36, 28]` (92t post-freeze!)
     - `fy2.si` (`五指拳心剑`): `5` distinct sword impacts spaced `14` ticks apart (`[20, 56, 28]` = 104t!)
     - `lg.i` (`撼世龙锤`): `[18, 34, 24]` (76t)
     - `lg.wi` (`龙啸波`): `[16, 36, 22]` (74t)
     - `lg.si` (`气盖山河`): `[24, 42, 28]` (94t)
     - `lg2.si` (`龙门崩界`): `[24, 44, 28]` (96t)
     - `lg3.si` (`三气归来·九击终焉`): `[24, 60, 28]` (112t, 9 rhythmic impacts!)

3. **Issue C — Long-Range BVN Teleport (`L` `瞬步`)**:
   - `dash = 480`, `air_dash = 440`, `ghost_step (S+L) = 500`, behind-back cross-up offset `other.x + toward * 135.0`.
   - `dash_stamina_cost = 20`, `dash_travel_ticks = 4`, `dash_invul_ticks = 14`.
   - Supports **Guard-Dash (`防御中按L`)** and **100-Qi Hitstun Escape (`受击替身 L`)**.
   - Visual: 3-ghost fading trail via `E-vfx-teleport-afterimage`.

4. **Issue D — Seamless 3200px Wide Stage & Smooth BVN Camera (Zero `pan_limit = 128` Lock)**:
   - `stages.json` `wangting` & `tianting`: `left: 0, right: 3200`, `spawn: [[1380, 555], [1820, 555]]`, `pan_limit: 1200`.
   - `camera_rig.gd`: Smooth continuous damped zoom `[0.85, 0.94]` (ZERO cliff at `width = 520`), `1.04x` focus during Super Freeze, **1:1 ground-tile world scroll (`ground_parallax = 1.0`) with seamless horizontal tiling/mirroring**, ZERO vertical shrinking of background layers, plus corner totems `E-vfx-stage-corner-totems` at `x = 140` & `x = 3060`.

5. **Issue E — High-Speed Bidirectional BVN Sprint & Fluid Low-Slung Pose**:
   - Pressing `A` (`-1`) or `D` (`+1`) immediately turns `face = dir` and enters full sprint (`E-*-run`, `38°` forward lean, `8px` stride bob):
   - `ground_velocity_world = 24.0` (`12.0` actual world px/tick = `720 px/s`), `jump_run_velocity = 21.0`, `run_accel_ticks = 2`, `run_frame_ticks = 2`.
   - Instant 1st-tick dodge-cancel from run/brake into Jump (`K`), Teleport (`L`), or Guard (`S`).

6. **+50% Pro Polish Additions**:
   - **Clash (`拼刀/对波`)**: Simultaneous active hitboxes (`±3t`) -> `10t` clash freeze + `E-vfx-clash-shockwave` + mutual `96px` pushback + `+12` Qi.
   - **Guard-Crush Gauge**: Blocking drains guard meter; break triggers `42t` stun + `E-vfx-guard-crush`.
   - **Wall-Bounce & Asymmetric Hitstop**: Corner knockback (`> 22`) bounces off `x = 120` / `x = 3080` once per combo (`vy = -15`, `vx = -face * 8`).
   - **Procedural Layered Combat Audio (`combat_sfx_synth.gd`)**: Pure GDScript PCM/WAV synthesizer hooked into `combat_audio.gd`.

## 2. Exact New Script APIs
- `scripts/battle/combo_rhythm_controller.gd` (`class_name ComboRhythmController extends RefCounted`):
  - `func reset(fighter_id: String = "") -> void`
  - `func on_normal_start(fighter_id: String, slot: String, move_data: Dictionary, hit_frame: int) -> void`
  - `func buffer_normal_input(fighter_id: String, elapsed: int, next_slot: String) -> bool`
  - `func try_consume_chain(fighter_id: String, elapsed: int, contact: bool) -> String` # returns "" until elapsed >= min_commit_tick!
  - `func get_beat_metrics(fighter_id: String) -> Dictionary`
- `scripts/battle/locomotion_controller.gd` (`extends RefCounted`):
  - `func reset(f = null) -> void`
  - `func step(f, dir: int = 0, grounded: bool = true, locked: bool = false, accel_ticks: int = 2, frame_ticks: int = 2) -> Dictionary`
  - Note: Bidirectional! When `dir != 0`, fighter turns `face = dir` and enters `PHASE_START -> PHASE_RUN` (`E-*-run`) at `speed_scale` (`0.88..1.0`); `PHASE_STOP` on release (`dir == 0`).
- `scripts/battle/combat_theater.gd` (`extends RefCounted`):
  - `func check_clash(p1, p2, p1_box: Rect2, p2_box: Rect2) -> Dictionary`
  - `func trigger_super_freeze(caster_id: String, tier: int, title: String) -> Dictionary` # tier 1=28t, tier 2=46t
  - `func step_theater() -> Dictionary` # returns `{freeze_active, dim_alpha, banner_text, banner_side, camera_zoom_boost}`
- `scripts/battle/camera_rig.gd`:
  - Existing `update(...)` & `draw_stage_layers(...)` preserved, upgraded with `3200px` seamless tiling, `ground_parallax = 1.0`, smooth `[0.85, 0.94]` zoom + `theater_zoom_boost`.
- `scripts/battle/combat_sfx_synth.gd`:
  - `func synthesize_bank() -> Dictionary` # returns `{event_name: AudioStreamWAV}` for clash, heavy_hit, blade_swing, super_freeze, guard_crush, dash_whoosh.

## 3. Complete New PNG Asset Manifest (All in `assets/sprites/enhanced/` + `data/landmarks/`)
- **Pack 3 (`28` x `256x256` 4x4=16f)**:
  - `10` Redrawn `38°` Low-Slung Sprint & Transition: `E-{fy,fy2,lg,lg2,lg3}-run.png`, `E-{fy,fy2,lg,lg2,lg3}-move-trans.png`
  - `14` Missing Link & 6th Finisher (FY/FY2/LG): `E-fy-link12.png`, `E-fy-link23.png`, `E-fy-link34.png`, `E-fy-link45.png`, `E-fy-link56.png`, `E-fy-j6.png`, `E-fy2-link12.png`, `E-fy2-link23.png`, `E-fy2-link34.png`, `E-fy2-link45.png`, `E-fy2-link56.png`, `E-fy2-j6.png`, `E-lg-link12.png`, `E-lg-link23.png`, `E-lg-link34.png`, `E-lg-link45.png`, `E-lg-link56.png`, `E-lg-j6.png` -> wait: that's `10 + 18 = 28`! Exact count = `28`!
- **Pack 4 (`14` x `256x256` 4x4=16f + `12` x `512x512` 4x3=12f = `26` sheets)**:
  - `14` LG2 & LG3 Dedicated Normal Chains (`256x256`): `E-lg2-j1.png`..`E-lg2-j6.png` + `E-lg2-link56.png` (7 sheets), `E-lg3-j1.png`..`E-lg3-j6.png` + `E-lg3-link56.png` (7 sheets) -> `14` sheets! (Plus shared link fallback or `lg` links for `lg2/lg3` 12..45).
  - `12` New `512x512` (4x3=12f) Polish VFX Sheets:
    1. `E-vfx-fy-cast-sigil.png` (Blood-Gold Gu Formation Seal beneath Fang Yuan during windup)
    2. `E-vfx-lg-cast-draconic-aura.png` (Imperial-Gold Dragon Rune Circle beneath Duke Long during windup)
    3. `E-cutin-fy-hq.png` (Fang Yuan / Spring Autumn Cicada / Blood-Moon HQ Super Cut-In)
    4. `E-cutin-lg-hq.png` (Duke Long / Dragon-Emperor HQ Super Cut-In)
    5. `E-vfx-clash-shockwave.png` (X-Shaped Sword/Fist Clash Starburst)
    6. `E-vfx-guard-crush.png` (Shattering Jade/Gold Hexagonal Shield Break)
    7. `E-vfx-teleport-afterimage.png` (3-Ghost Ink/Lightning Shunpo Trail)
    8. `E-vfx-ground-dash-dust.png` (Sprint Kick-Off, Skid Brake & Landing Dust Plumes)
    9. `E-vfx-wall-bounce-crack.png` (Vertical Arena Edge Impact Shockwave)
    10. `E-vfx-parry-counter-flash.png` (Reverse Flow River & Nine-Dragon Counter Golden Ring)
    11. `E-vfx-fy-u-trail.png` (Readable Flying Dark-Sword / Bone-Spear Wake)
    12. `E-vfx-stage-corner-totems.png` (Ancient Gu-Jade & Heaven-Court Pillars for `x=140 / 3060`)
