# 第 1 轮独立 QA 验收报告（T9-R1）

- **被测分支 / 提交**：`s6/R1-rc`，合包交接提交 `16111fb`，被测代码合并提交 `9e768ed`（基于 `main@c38d2d9`，基线标签 `stage5d-baseline@717d901`）。
- **验收结论**：**不通过，阻断出包。** 本轮共有 T2（M1/M2 缩放跳变超标且 `tools/qa-stage5a.gd` 调用已删接口导致 `build.ps1` 阻断）、T6（镜头残留耦合未删且 `tools/qa-camera-isolation.gd` 缺失）、Gate 11/12（2/15 门禁未通过）四项阻断问题；T0 与 T7 源码/发行态实测通过。

---

## 一、各任务验收结论

| 任务 | 分支 / 状态 | 结论 | 理由与打回要求 |
|---|---|---|---|
| **T0** 标准对局 | 已合入 `main` | **通过** | 连续两次运行 `tools/qa-golden-match.gd -- verify tools/golden` 均返回退出码 `0`，G1–G5（各 720 tick）与 G6（1,200 tick）合计 4,800/4,800 tick 逐帧一致，不依赖 `match_replay.gd`。 |
| **T1** 测量尺子 | `s6/T1-metrics`（只读提取） | **通过** | `tools/qa-locomotion.gd` 与 `tools/metrics-report.py` 在 `s6/R1-rc` 上正常采集 11 场景 2,240 样本，8/8 契约检查通过，包围盒自洽最大偏差 `0.000 px`。 |
| **T2** 缩放统一 | 已合入 `s6/R1-rc`（`1964141`） | **不通过（打回）** | 1. 站立身高中位数达标（fy `120.00`、lg/lg3 `122.00` 世界 px），但 S1 跑步与站立中位数差实测 `9.66%–11.60%`（上限 `≤ 3%`）；<br>2. M2 帧间身高跳变峰值达 `42.38%`（`S1_fy` tick 179→180 `E-fy-run#11` 切 `E-fy-move-trans#4`），`S1_lg` 起步切跑步 `30.09%`、`S2_fy` `砍1→砍2` `22.73%`，远超 `≤ 2%` 目标；<br>3. `pose_resolver.gd` 删除 `lock_fallback_jump_height()` 后，`tools/qa-stage5a.gd` · `check_camera()` 仍在调用该接口，导致 `build.ps1` 在 `stage5a` 回归阶段报 `SCRIPT ERROR` 并阻断（退出码 `1`）；<br>4. Gate 11 实测 38 项动作运行时高度差超 5%（最高 `50.00%`）。需联动 T3/素材重绘或标定修正图集尺度并清理 `qa-stage5a.gd` 失效调用。 |
| **T6** 镜头隔离 | 已合入 `s6/R1-rc`（`9e768ed`） | **不通过（打回）** | 1. 验收脚本 `tools/qa-camera-isolation.gd` 缺失（退出码 `1`，`File not found`），三组极端镜头参数 14,400 tick 隔离测试未完成；<br>2. `scripts/battle/camera_rig.gd` 仍保留 `screen_leash`、`max_fighter_separation()`、`_apply_screen_leash()`、`screen_ceiling()`；`fighter.gd` · `start_air_jump()` 与 `advance()` 仍保留非 `modern` 的 `screen_top` 分支；`arena.gd` 仍保留 `screen_ceiling()` 转发。需交付函数删除与 `tools/qa-camera-isolation.gd` 并通过三组极端参数全量验证。 |
| **T7** 去日志与删回放 | 已合入 `s6/R1-rc`（`92de7d1`） | **通过（附遗留清理项）** | 1. 静态审计确认 `match_replay.gd` 已删除，`data/config/replay-v11-balance.json` 与 `battle_qa.gd` · `replay_snapshot()` 保留，`arena.gd` 仅剩 `replay_snapshot()` 包装与调用；<br>2. 候选 EXE 隔离实机复核：默认无参运行 `FateCourtDuel.exe` 退出码 `0`，用户目录无 `combat.log`、`ai_60s.log` 与 `last_replay*.json`；追加 `-- --log` 运行生成 `combat.log` 与 `ai_60s.log`，仍无 `last_replay*.json`；<br>3. 遗留项：历史工具 `tools/qa-stage4b-replay.gd`、`tools/qa-stage5c-hard.gd`、`tools/qa-stage5c-replay.gd` 仍引用已删玩家回放 API，待调度安排清理或切换至 T0 快照。 |
| **T10** 合包与门禁 | `s6/R1-rc`（`16111fb`） | **不通过（按阻断处理）** | 合包过程未引入违禁阶段开关（`stage6*`/`legacy_*`/`replay_v*`）或 D1 跑速修改；正确拦截出包并如实上报 T2/T6/Gate 11/12 阻断。需注意本次复测发现 `build.ps1` 在 `stage5a` 回归即因 `lock_fallback_jump_height` 报错中止，待 T2/T6 回修并补齐 Gate 12 压测后重新合包。 |
| **T3-Step1**（并行参考） | `s6/T3-run-art`（未合入） | **视觉评审待签字** | 已对 `handoff/T3/fy-keyframes.png` 执行多模态目检（详见第四节「一般」与「建议」项）。 |
| **T12**（并行参考） | 未见分支/产物 | **未交付** | 仓库与工作树均未检索到 `T12` 分支或 `handoff/T12/` 样张，比例选择 D7 仍待 T12 交付后由人类确认。 |

---

## 二、T1 指标对比表（`baseline.json` vs `s6/R1-rc`）

基线：`s6/T1-metrics:handoff/T1/baseline.json`（`aa117e7`）；现测：`handoff/T9-R1/metrics.json`（`16111fb`）。

### 2.1 分角色核心指标（M1–M7）

| 指标 | 基线实测 | R1-rc 实测 | 增量 / 变化 | 目标 | 通过? |
|---|---:|---:|---:|---|---|
| M1 站立身高中位数（fy / lg / lg3） | 120.00 / 122.00 / 122.00 | 120.00 / 122.00 / 122.00 | +0.00 / +0.00 / +0.00 | 120 / 122 ±1 世界 px | **是** |
| M1 跑步身高中位数（fy / lg / lg3） | 112.90 / 115.50 / 115.50 | 108.41 / 107.85 / 107.85 | -4.49 / -7.65 / -7.65 | — | — |
| M1 跑步相对站立差（fy / lg / lg3） | -5.92% / -5.33% / -5.33% | -9.66% / -11.60% / -11.60% | 恶化 3.74–6.27 个百分点 | 绝对值 `≤ 3%` | **否** |
| M2 帧间身高跳变最大值 | 17.26%（`S1_lg`） | 42.38%（`S1_fy` t=179→180） | +25.12 个百分点（+145.50%） | 动作切换 `≤ 2%` | **否** |
| M2 典型异常跳变定位 | `E-lg-move-trans#0`→`run#0` 17.26% | `E-fy-run#11`→`move-trans#4` 42.38%；`E-lg-move-trans#0`→`run#0` 30.09%；`E-fy-j1#9`→`link12#0` 22.73% | 均显著放大 | `≤ 2%` | **否** |
| M3 根点抖动 RMS（fy / lg / lg3） | 19.87 / 19.89 / 19.07 | 19.44 / 19.09 / 17.91 | -2.17% / -4.03% / -6.05% 屏幕 px | 待 T3/T4 消除 | — |
| M3 根点抖动最大（fy / lg / lg3） | 61.22 / 72.99 / 69.15 | 64.86 / 70.33 / 65.00 | +5.95% / -3.64% / -5.99% 屏幕 px | 待 T3/T4 消除 | — |
| M4 垂直起伏峰峰值（fy / lg / lg3） | 9.57 / 9.40 / 9.40 | 9.41 / 9.40 / 9.40 | -0.16 / +0.00 / +0.00 世界 px | 待 T3/T4 消除 | — |
| M5 步幅比近似（fy / lg / lg3） | 5.24 / 3.82 / 4.81 | 5.45 / 4.09 / 5.16 | +4.14% / +7.10% / +7.10% | 待 T3/T4 | — |
| M6 屏幕占比 sep120 / 300 / 600 / 900 | 0.1880 / 0.1872 / 0.1811 / 0.1749 | 0.1880 / 0.1872 / 0.1811 / 0.1749 | +0.0000 | sep300 合理性 `0.17–0.19` | 是（待 T12/T5） |
| M7 镜头位移最大值 / 缩放变化最大值 | 0.00 世界 px / 0.0038 | 0.00 世界 px / 0.0038 | +0.00 / +0.0000 | 静止稳定 | 是 |

### 2.2 `bake-fighter-scale.py` 离线偏差复核

运行 `python tools/bake-fighter-scale.py`（退出码 `0`）：5 形态基准参考（`fy/fy2` 176 px → `px_to_world=0.681818182`，`lg/lg2/lg3` 181 px → `px_to_world=0.674033149`），共检查 74 张图集，其中 44 张图集中位身高相对待机参考帧偏差超过 4%（`REPORT`），集中于 `E-*-run`（-9.66% 至 -20.44%）、`E-*-move-trans`（+18.75% 至 -17.13%）及 `E-*-link*`（最高 +18.75%）。

---

## 三、门禁（Gate 1~15）、构建与专项测试实测

| 检查项 | 命令 / 依据 | 实测结果 | 通过? |
|---|---|---|---|
| **T0 标准对局（两次）** | `tools/qa-golden-match.gd -- verify tools/golden` | 两次均退出 `0`，4,800/4,800 tick 一致（`t0-golden-verify.txt`） | **是** |
| **T6 镜头隔离测试** | `tools/qa-camera-isolation.gd` | 退出 `1`（`File not found`）（`t6-camera-isolation.txt`） | **否（阻断）** |
| **build.ps1 端到端构建** | `build.ps1 -Output <scratch>` | 导入、导出 PCK（147,832,180 B / 140.98 MiB）、`self-test`、`matrix`、`mobility`、`stage4` 通过；执行到 `stage5a` 报 `SCRIPT ERROR: Nonexistent function 'lock_fallback_jump_height'` 退出 `1`，ZIP 未生成（`build-check.txt`） | **否（阻断）** |
| **T7 发行态日志与存档** | 实机运行导出 `FateCourtDuel.exe`（默认 / `-- --log`） | 默认模式退出 `0`，无 `combat.log`、`ai_60s.log`、`last_replay*.json`；`-- --log` 模式生成两份日志且无回放 JSON（`t7-release-check.json`） | **是** |
| **Gate 01–10** | `audit-stage5d-anti-slop.py`（UTF-8 运行日志） | 10/10 全部通过（含 Gate 03 60Hz==4Hz 节拍 `[15,15,16,16,17,34]`）（`gates.json`） | **是** |
| **Gate 11 姿态显示高度一致性** | 同上（输入 `qa-stage5c-scale.txt`） | 失败：38 项运行时高度差超过 5% 上限，最高为 `fy2 砍3 (stage3c/C-fy2-j3/0)` `50.00%`（`gates.json`） | **否（阻断）** |
| **Gate 12 180s Hard 压测与 PCK 上限** | 同上（传入候选 `.pck`） | `.pck` 体积 `140.98 MiB <= 150.00 MiB` 通过；但缺少实际 Godot Hard vs Hard 对打与确定性报告，整体失败（`gates.json`） | **否（阻断）** |
| **Gate 13 头身比（D3 降级警告）** | 同上 | 测量 640/640 格，最大头宽比 `0.308`（阈值 `0.34`），通过（`gates.json`） | **是** |
| **Gate 14–15 无人物特效与特写层级** | 同上 | 全部通过，`STAGE5D_CUTIN_PASS` / `STAGE5D_ENGINE_PASS`（`gates.json`） | **是** |

---

## 四、主观画面与多模态评审（Gemini 视觉检视）

实机录制输出：
- `handoff/T9-R1/S1.mp4`（800×600 @ 60 FPS，1,080 帧，含 `S1_fy` / `S1_lg` / `S1_lg3` 各 360 帧，另附分角色 `S1_fy.mp4`、`S1_lg.mp4`、`S1_lg3.mp4`）；
- `handoff/T9-R1/S4.mp4`（800×600 @ 60 FPS，480 帧，含 `sep120/300/600/900` 各 120 帧）；
- 四间距截图：`S4-sep120.png`、`S4-sep300.png`、`S4-sep600.png`、`S4-sep900.png`（及无 HUD 参照 `S4-sep300-nohud.png`）。

按「严重 / 一般 / 建议」分级记录画面问题如下：

### 【严重】1. 跑步启停与图集切换时人物瞬间胀缩（高达 42.38%）
- **实机表现**：在 `S1_fy` 中，持续跑步帧（`E-fy-run#11`）世界身高为 `103.0` px，低于王庭石柱顶端的莲花宝珠；而在下一 tick 切入刹停帧（`E-fy-move-trans#4`）时，人物瞬间放大至 `146.6` px（+42.38%），头顶明显高出石柱宝珠；从起步/刹停切回跑步（`t=210→211`）时又骤缩至 `110.5` px（-22.86%）。视觉上产生强烈的“忽大忽小弹跳感”。
- **证据截图**：[issue-01-s1-scale-jump.png](issue-01-s1-scale-jump.png)（并见 `S1.mp4` / `S1_fy.mp4`）。

### 【严重】2. 跑步循环根点水平剧烈抽动与高速滑步
- **实机表现**：由于 `E-*-run.json` 的 `foot_anchor.x` 在前后脚之间大幅跳变且仍以 `run_frame_ticks=2` 推进，`S1_fy` / `S1_lg` / `S1_lg3` 的屏幕包围盒水平中心残差峰值分别达到 `64.86`、`70.33`、`65.00` 屏幕 px（RMS `17.91–19.44` px），人物身体相对地面呈现前后抽搐与明显的“脚底打滑”。
- **证据截图**：[issue-02-s1-root-jitter.png](issue-02-s1-root-jitter.png)（并见 `S1.mp4`）。

### 【严重】3. 普攻连段（J1–J6）与空中/受击动作显示高度剧烈漂移
- **实机表现**：在 `S2_fy`、`S2_lg` 连段中，移除逐帧锁高后，原图集本身有效像素高度不统一以及特效像素并入包围盒的问题直接暴露。`S2_fy` `砍1→砍2` 跳变 `22.73%`（`120.0 → 147.3` 世界 px），`S2_lg` 在 `砍1` 出爪帧（`t=9`）因巨大龙爪特效被计入纹理包围盒，测得世界高度 `134.7` px，随后缩回 `123.2–126.6` px；`qa-stage5c-scale.gd` 测得 `fy2` `砍3` 运行时高度差高达 `50.00%`（Gate 11 阻断）。
- **证据截图**：[issue-03-s2-combo-drift.png](issue-03-s2-combo-drift.png)。

### 【一般】4. 人物与王庭背景参照物比例失调（人物偏大）
- **实机表现**：在 `S4-sep300.png` 与 `S4-sep300-nohud.png` 中，方源站立屏幕高 `112.3` px（占 600 px 视口高度的 `18.72%`），王庭白玉栏杆横栏仅齐人物胸肩部，石柱加宝珠几乎与人物等高，削弱了王庭宏大建筑的空间纵深感（符合 D4 决策判断）。
- **证据截图**：[issue-04-stage-proportion.png](issue-04-stage-proportion.png)、[S4-sep120.png](S4-sep120.png)、[S4-sep300.png](S4-sep300.png)、[S4-sep600.png](S4-sep600.png)、[S4-sep900.png](S4-sep900.png)。

### 【一般】5. 并行 T3-Step1 四关键帧上半身动态过于静态（多模态目检）
- **实机/样张表现**：检视 `s6/T3-run-art` 的 `handoff/T3/fy-keyframes.png` 四格关键帧（右脚接触、下压、经过、腾空）：角色像素清晰度、服饰风格与步幅跨度（`165 px`）表现良好，骨盆稳定且无透明边缘溢墨；但四格的**双臂摆姿、头肩朝向与长发飘动轮廓高度一致**，仅下半身跨步变化，且第 2 格（下压）前腿膝部与后脚有局部遮挡。若直接补齐 16 帧，奔跑时上半身会显得僵硬。
- **建议**：在 T3 第二步补齐 16 帧时，为上下半身加入合理的对侧摆臂相位差与发丝/衣摆起伏，并在下压/经过帧拉明暗描边区分前后腿层次。

### 【建议】6. 战斗场景与 HUD 视觉完整度良好
- **实机表现**：`S4-sep120/300/600/900.png` 中，镜头随间距平滑缩放（`0.94 → 0.873`），人物足底与地砖接触稳定（静止 `max_delta_camera=0.00`）；顶部血条/气槽/计时器与底部援护头像排版清晰，T7 删除玩家回放后标题页与结算页按钮布局干净无残留。建议在后续 T5 完成人物/场景比例调整后再统一复测四间距与 HUD 留白。
