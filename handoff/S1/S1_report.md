# Stage 7 — S1 Art, Locomotion, Air/Hit Atlases & Halo Cleanup Report

- **Branch**: `s7/S1-art-locomotion-air-hit`
- **Worktree**: `D:\游戏开发\Stage5D-final\s7-S1-art-locomotion-air-hit`

## 1. Completed Deliverables

1. **5-Form Authentic Garment Compact Forward-Lean Sprint Redraw (`E-*-run` & `E-*-move-trans`)**:
   - Restored 1:1 `idle` lower-body garments across all 160 cells (`10 × 1024×1024`, `4×4` `256×256`):
     - `fy` / `fy2`: Full ankle-length split dark robes (`lower_w_med = 101.5~119.0 px >= 36 px`), inner crimson/silver trim, and sturdy boots. Zero 10px stick legs.
     - `lg` / `lg2` / `lg3`: Full black-and-gold dragon-flame wide martial trousers (`lower_w_med = 108.0~136.0 px >= 36 px`), heavy greaves, purple-red horns, and lush violet manes (`#6E3CA8..#A86CF0`).
   - BVN compact sprint posture (`root = [128.0, 240.0]`):
     - Torso forward lean: `20.0°~22.2°` (`run`), `16.5°~22.2°` (`move-trans`) ∈ `[14°, 28°]`.
     - Lowered sprint height: `158~163 px` (`fy/fy2`), `161~166 px` (`lg/lg2/lg3`) ∈ `[150, 168]`.
     - Compact stride sweep: `57~74 px` (`run`), `62~84 px` (`move-trans`) ∈ `[54, 92]` (eliminating 140+ px compass splits).
     - Full-cycle vertical dynamic bob: `7~11 px >= 6.0 px`; ground-support pelvis bob: `2~5 px <= 5.0 px`.

2. **10 New Native `256×256` Jump & Hit Atlases (`E-*-air` & `E-*-hit`, `pack: 7`)**:
   - Added `assets/sprites/enhanced/E-{fy,fy2,lg,lg2,lg3}-{air,hit}.png` and `data/landmarks/E-{fy,fy2,lg,lg2,lg3}-{air,hit}.json`.
   - Enforced Frame-0 Height Iron Law (`marks[0].foot_anchor[1] - marks[0].head_top[1]`):
     - `fy` / `fy2`: `240 - 64 = 176 px` (`0.00%` scale drift vs `idle_reference`).
     - `lg` / `lg2` / `lg3`: `240 - 59 = 181 px` (`0.00%` scale drift vs `idle_reference`).
     - All 16 frames anchored with `root = [128.0, 240.0]`; knockdown frames (`hit[13..14]`) rest flush at `foot_anchor.y = 240`.
   - Appended all 10 entries to `data/config/stage5c-atlases.json` under `"pack": 7` (`total_slots = 121`), keeping `pack: 3` (`28`) and `pack: 4` (`26`) untouched.

3. **Legacy Halo Cleanup (`0 < alpha <= 24` -> `(0, 0, 0, 0)`)**:
   - `art/pixel/stage3a/*.png`: cleared `116,737` halo noise pixels across 12 PNGs (0 dimension changes).
   - `art/pixel/stage3c/*.png`: cleared `1,495,854` halo noise pixels across 97 PNGs (0 dimension changes).

4. **Validation & Bake Tooling Upgrades**:
   - `tools/check-run-cycle.py`: updated to compact BVN gates (`54 <= span <= 92`, `14° <= max_lean <= 28°`, `height in [150, 168]`, `cycle_bob >= 6.0`, `ground_pelvis_bob <= 6.0`, and `lower_w_med >= 36 px` anti-stick-leg hard gate).
   - `tools/bake-fighter-scale.py`: fixed `run_stride_world = 384.0` and added `--dry-run` / `--out` preview flags (leaving `data/config/fighter-scale.json` untouched for S2/S5).
   - `tools/stage5d-head-review.json`: updated exact SHA-256 digests and 16-frame `skull` / `mane_roots` regions for all 20 S1 body atlases (`run`, `move-trans`, `air`, `hit`).

5. **Multimodal Visual Self-Check Artifacts**:
   - `handoff/S1/montage_run_vs_idle.png`
   - `handoff/S1/montage_air_hit.png`
   - `handoff/S1/{fy,fy2,lg,lg2,lg3}-run.gif`
   - `handoff/S1/fighter-scale-preview.json`
