# Stage 9 W6 Integration Handoff (`s9/overhaul-rc`)

## 1. Merge & Clean Source Commit
- Worktree: `D:\游戏开发\Stage5D-final\s9-W6-integration`
- Base: `s8/baseline` (`a6ec629`)
- Merged branches (0 merge conflicts):
  1. `s9/w1-ui-fonts` (`63ee44d`)
  2. `s9/w2-combat-core` (`fe76d1f`)
  3. `s9/w3-balance-data` (`ec81487`)
  4. `s9/w4-vfx-anim` (`7bd1bbd`)
  5. `s9/w5-hitfeel-qa` (`1ed2360`)
- Clean `source_commit`: `e8f3819b5d2d9686ffc24b86b087cbff29f9b319`

## 2. Cross-Branch Seam Fixes Sealed in W6
1. **Guard Crush VFX Signature & Dedup (`arena.gd:2049`, `vfx_renderer.gd:688`)**: Fixed runtime type mismatch where `arena.gd` passed `(Vector2, int, String)` to `on_guard_crush(x, y, face: int)`, and added same-tick dedup so guard crush glass shatter triggers cleanly once.
2. **100% Zero-Chip Guard Iron Rule (`fighter.gd:369,1687`, `tools/qa-stage9-overhaul.gd`)**: Set fallback `super_chip_rate` default to `0.0` (matching W3 JSON `chip_rate=0.0, super_chip_rate=0.0`) and added explicit 300-Qi super guard zero-chip assertion in `qa-stage9-overhaul.gd`.
3. **Projectile Guard Shard Palette & 60fps Sub-Frame Interpolation (`arena.gd:2409`, `fallback_vfx.gd`, `vfx_renderer.gd`)**: Routed incoming projectile `profile_id` into `on_guard_impact` shatter shards, wired `render_interp_alpha` into custom projectile drawing, and replaced bowtie-prone ribbon/wave-tip quads with safe non-degenerate triangle pairs (0 polygon triangulation errors).
4. **HUD Guard Crush Sync (`scripts/ui/hud_view.gd`)**: Wired `f.get("guard_crushed")` alongside `guard_ratio`/`status_frames` for instant `【破防】` cinnabar stamp reaction.
5. **PCK Font Inclusion (`export_presets.cfg`)**: Added `assets/fonts/*.ttf` to `include_filter` and verified both `.ttf` files and `.fontdata` imported resources inside `FateCourtDuel.pck`.
6. **Golden G8 Guard-180 Calibration (`tools/qa-golden-match.gd`)**: Extended G8 pressure duration to drain Stage 9's 180-point guard meter cleanly to 0 and recorded fresh 60Hz canonical golden snapshots (`G1..G12`).
7. **Clash Qi Alignment (`scripts/battle/combat_theater.gd`)**: Updated `CLASH_QI := 24.0` to match Stage 9 `qi_economy.clash_bonus = 24.0` while keeping Gate 08 15/15 PASS.
8. **Audit R2 Polish (`scripts/ui/select_view.gd`, `scripts/fighter_manifest/fighter_manifest.gd`)**: Dynamic name/badge width & `P.fit_font_size` spacing guaranteeing `>= 10px` clean gap for 2–6 char fighter names on both 1P/2P cards (visually verified on `01_pixel_ui_title_and_select.png` panel 03 「太白剑仙」 vs 「剑道 · 试炼」); removed residual hardcoded fighter-ID reach/height fallback dictionaries from `FighterManifest` (generic default `1.0`).

## 3. Standalone Release Build Hashes
- `build/Stage9-Windows/FateCourtDuel.exe` (mirrored to `build/Stage8-Windows/` & `build/Stage7-Windows/`)
  - Bytes: `109268480`
  - SHA-256: `D34D36F3BE1A6C49C56525AE86469B92E4F417DDF0B43CF00DD80C385C4B0562`
- `build/Stage9-Windows/FateCourtDuel.pck` (mirrored to `build/Stage8-Windows/` & `build/Stage7-Windows/`)
  - Bytes: `163777584`
  - SHA-256: `282565CDD344FD2749F11E6BAD3038485A7890719706B1269173CFB0B52FC058`
- Standalone isolated OpenGL smoke test (`$env:TEMP`): `exit=0`, `0 stderr lines`, `180 frames`.

## 4. QA Gates (18/18 PASS)
- `tools/qa-stage9-overhaul.gd -- --strict-all`: `STAGE9_OVERHAUL_PASS` (`W1..W5` all `true`)
- `tools/audit-stage8-golden.py`: `12/12 MATCH (strict)` + `CAMERA_ISOLATION PASS`
- `tools/audit-stage5d-anti-slop.py --require-pck`: `15/15 PASS, 0 WARN`
- `tools/qa-stage8-settings.gd`: `195/195 PASS`
- `tools/qa-stage8-manifest-extensibility.gd`: `PASS`
- `tools/qa-stage4.gd` (+ `restart`): `0 failures`, host `%APPDATA%\FateCourtDuel\` 0 pollution
- `tools/qa-stage5c.gd --require-stage5c-assets`: `STAGE5C_ENGINE_PASS`
- `tools/qa-stage5c-scale.gd`: `45/45 + 35/35 PASS`
- `tools/qa-stage5d.gd`: `STAGE5D_ENGINE_PASS` + `STAGE5D_CUTIN_PASS`
- `tools/qa-locomotion.gd`: `PASS`
- `tools/check-run-cycle.py`: `10/10 ATLASES PASS`
- `tools/qa-stage5c-hard.gd`: `HARD_VS_HARD_PASS` (180s, 10815 physics steps, 0 crashes, 2/2 deterministic replays)

## 5. OpenGL Visual Proof & 60fps Video (`handoff/S9/visual-proof/`)
1. `01_pixel_ui_title_and_select.png` (`1600x1200`)
2. `02_pixel_ui_settings_pause_hud_result.png` (`1600x1200`)
3. `03_guard_sword_tsunami_zero_passthrough_strip.png` (`1600x1200`)
4. `04_sword_tsunami_and_combo_slashes_60fps_strip.png` (`1600x1200`)
5. `05_heavy_hitfeel_and_lg_phase_reach_strip.png` (`1600x1200`)
6. `s9_live_60fps_showcase.mp4` (`1600x1200 @ 60fps`, `1080 frames = 18.00s`, `30,942,718 bytes`)
