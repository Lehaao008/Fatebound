# S4 交接 · BVN 近景肉搏 1.05~0.75 高动态镜头 + 4400px 宽幅战场 + 解耦匀步状态机 + 真值尺升级

- 分支：`s7/S4-camera-stage-metrics`
- 自测：`tools/qa-locomotion.gd` → `handoff/S4/baseline.json`；`tools/metrics-report.py --strict` → `handoff/S4/metrics.md`（退出码 0）
- 改前基线：`handoff/S4/baseline-pre.json` / `handoff/S4/metrics-pre.md`
- 静帧证据：`handoff/S4/preview/sep300.png`（近景 1.05，0 黑边，护栏落在武者腰膝比例）

## 改动文件（全部在白名单内）

| 文件 | 改动 |
| ---- | ---- |
| `data/stages.json` | `wangting` / `tianting`：`right` 3200 → **4400**、`spawn` → `[[1980,555],[2420,555]]`、`layers.pan_limit` 1200 → **1800**、`layers.ground_parallax` → **1.0**、`layers.ground_world_height` 468 → **320**、新增 `layers.corner_totems`（`x:[180,4220]`、`foot_y:544`、`world_height:220`） |
| `scripts/battle/camera_rig.gd` | `ZOOM_NEAR 1.05` / `ZOOM_FAR 0.75` / `ZOOM_SEP_START 180` / `ZOOM_SEP_SPAN 600`（连续三次 smoothstep，无断崖）；`OMEGA_X 11.0` / `OMEGA_Y 8.5` / `OMEGA_Z 9.0` / `ZOOM_STEP_MAX 0.012`；新增 `var ground_parallax: float = 1.0` 显式声明；浮空 `y < -40` 起平滑上抬镜头（封顶 96 屏幕 px，地面参照始终同框）；far / mid 改为以地平线为锚点向上绘制，基准高 500 / 480 px，缩放系数按 `lerpf(1.0, projection / ZOOM_NEAR, 0.35 / 0.65)` 耦合，far 上缘之上由天空渐变无缝延展；`corner_totems` 支持 `foot_y` |
| `scripts/battle/locomotion_controller.gd` | 新增 `RUN_CELL_TICKS := 2`（16 格 × 2 tick = 32 tick/圈 = 384 wpx/圈）、`START_TICKS := 4`（2 格起步）、`STOP_TICKS := 6`（3 格刹车）、`TURN_TICKS := 4`（2 格转身）；跑步动画推进改为固定节拍，与像素脚跨彻底解耦；起步相位按节拍走 4 tick，速度仍按 `run_accel_ticks` 在 2 tick 内满速 |
| `tools/qa-locomotion.gd` | `BASELINE_TAG := "stage7-overhaul"`；`S4_sep*` 自动居中于 `(left+right)*0.5 = 2200`；`S1_*` 宽跑道 `1000 vs 3400`；`S2_*` 贴身肉搏 `1900 vs 1972`（72 wpx） |
| `tools/metrics-report.py` | `official_checks()` 与 `metric_rows()` 的 `S4 sep300` M6 目标带同步为 `(0.18, 0.23)` / `"0.18~0.23"` |

## 自测结果（`--strict` 退出码 0）

| 指标 | 改前 | 改后 |
| ---- | ---- | ---- |
| 官方合理性检查 / 契约检查 | 6/6、8/8 | **6/6、8/8** |
| M6 `sep300`（目标带 0.18~0.23） | 0.1563（93.8 px） | **0.2098（125.9 px）** |
| M6 `sep120 / 600 / 900` | 0.1573 / 0.1491 / 0.1419 | 0.2100 / 0.1524 / 0.1500 |
| M3 根点抖动 RMS | 0.765 px（max 6.31） | **0.006 px（max 0.05）** |
| M5 步幅比 | 1.0057 / 0.9960 / 0.9960 | 1.0145 / 1.0047 / 1.0047 |
| M4 接地起伏 | 0.047 px | 0.000 px |
| M7 `S4_sep*` 稳态 Δzoom | 0.004（120 tick 内始终未收敛） | **精确 0.0**（`sep120/300` 自 tick 102、`sep600/900` 自 tick 110 起逐 tick 差分恒为 0） |

`qa-stage5c.gd::check_mobility()` 100% 通过（首帧反向转身、跳跃取消刹车、首帧瞬步/防御取消均无报错）。

## 需要文件属主处理的事项（本 Agent 无权修改）

1. **`tools/qa-stage5c.gd::check_stages()` 4 项报错**（该文件在禁改清单）：`Wide stage wangting/tianting`（写死 `right==3200`、`pan_limit==1200`）、`Stage spawn wangting/tianting`（写死 `1380/1820`）、`Wide zoom limit`（写死 `0.68`）。
2. **`tools/qa-stage5c.gd::check_guard_and_wall()` 的 `Right corner wall bounce`**：用例写死 `a.x=2940 / b.x=3075` 并期望撞墙后 `b.x==3080`，这是 3200 宽舞台的右墙角；4400 宽后不再触墙，需按新边界重写坐标。
3. **`tools/audit-stage5c-master-polish.py` Gate 07**：任务书点名的两条已通过（`ground_parallax=1.0` 且零 `width=520` 缩放断崖）；但该门禁另有 `right_v != 3200` 的硬编码断言，`right=4400` 会报 `要求世界边界 [0, 3200]`，需门禁属主同步。
4. **`TRAINING_ZOOMS`（`[0.0, 0.78, 0.73, 0.68]`）** 未在任务书范围内，仍是旧镜头档位；训练模式手动档会落在新 `ZOOM_FAR=0.75` 之外，按需由镜头属主确认是否同步为 `1.05 / 0.90 / 0.75`。
5. **far / mid 的 parallax 说明**：任务书括注 `far ~0.18 / mid ~0.45`，但实际配置是 `wangting [0.03, 0.07]`（`data/config/stage3a-animation.json`）与 `tianting [0.1, 0.31]`（`data/stages.json`）。本版按「修改 far / mid 的绘制」执行，未改动 parallax 数值。
6. **`metrics-report.py` 的 `SETTLE_TICKS = 10`** 未在任务书范围内：报告「稳态 缩放增量（tick≥10）」列仍会把起手收敛段算进去（0.005~0.009），真实稳态 Δzoom 为精确 0.0（见上表）。
7. **`write_charts()` 的 M6 目标带**（`--png`）仍是旧 `0.17~0.19`；任务书只要求同步 `official_checks()` 与 `metric_rows()`，未改动。
