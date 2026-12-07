# W7 独立多模态实机画面与手感验收报告

- **验收角色**：Gemini 4 Carbon（只读独立 QA 与多模态视觉评审）
- **被测仓库与分支**：`D:\游戏开发\Stage5D-final\fate-v5` · `s6/overhaul-rc`（代码合包校准提交 `ce35dfdd80cee589627d0f576e1153e05000aef8`，W6 交接提交 `7b54f3c8fd1e5d058136d54922169a7b5a185fd1`）
- **被测发行包校验**：
  - W6 候选导出包 `D:\游戏开发\Stage5D-final\evidence\W6\Windows\FateCourtDuel.pck`：`149,661,920 B`（`142.73 MiB <= 2048 MiB`），`SHA256 = 63DC908DEF2EB1DAF35C11617996CEEE079641FED42687174DE7A90E36228C59`（与 `handoff/W6/qa/release-hashes.json` 一致）
  - 桌面路径实测包 `D:\Lehaao\Desktop\宿命决战_王庭之役_最新正式版EXE\FateCourtDuel.pck`：`147,801,780 B`，`SHA256 = 3611D50E0B49A09460463DDCF94E7A001497A5F7AE82C52563D31617185C5F4B`（**异常：与旧 `R1-rc` 基线包一致，详见【严重 3】**）
- **验收总评**：**不通过（有条件阻断打回 · Conditional Reject）**。W6 候选包 `14/15` 阻断门禁全绿、标准对局与镜头隔离 `100%` 逐帧一致、`0.78` 宽视野齐腰比例与真 · BVN 训练场表现优异；但实机多模态逐帧评审检出 **3 项阻断级（【严重】）问题**：① `W1` 折返动画连续 2 帧 180° 朝向反跳倒退滑行；② `W4/VFX` 普攻被 Stage 5B 巨型旧特效糊屏遮蔽 `W2` 新动作且 `砍1..砍5` 击退未接线导致胸贴胸顶牛；③ `W6/导出脚本` 桌面 EXE 已被脏预览工作树静默回退覆盖为旧版 `R1-rc`。

---

## 一、各并行分支与收口任务（`W1`~`W6`）独立验收结论

| 分支 / 任务 | 责任方 | 验收结论 | 理由与具体打回修改要求 |
| :--- | :--- | :--- | :--- |
| **`W1`**（`s6/W1-art-run10`） | Codex 6.2 Astra | **不通过（打回）** | **【严重 1】** `E-{fy,fy2,lg,lg2,lg3}-move-trans.png` 的格 `10..15` 在原图内朝左（`-1`），而格 `0..9` 朝右（`+1`），导致运行时折返格 `#12`、`#15` 与 `f.face=-1` 发生二次镜像而 180° 反跳倒退滑行 2 帧。**打回要求**：将五形态 `move-trans` 图集格 `10..15` 水平翻转统一为默认朝右（`+1`），并同步更新 `data/landmarks/E-*-move-trans.json` 格 `10..15` 各锚点横坐标为 `256 - x`。<br>**【一般 1】** 跑步 16 帧上半身头肩、双臂与发丝几乎静态冻结，建议补入微幅摆臂与衣发动态。 |
| **`W2`**（`s6/W2-art-normals15`） | Codex 6.2 Astra | **通过** | 15 张 256×256 十六帧（240 格）普攻图集全部落地，四拍武打结构（蓄劲→踏步→挥斩/龙爪→定架）清晰扎实，原色刃弧（`fy` 黑红血月、`fy2` 银白指剑、`lg` 紫金龙爪）辨识度高，头身与发色锁定原版，经 W6 归一化与 `bake` 后最大身高偏差 `1.12%`（仅 `E-lg-j6#15` 收势高度跨动作衔接需微调）。 |
| **`W3`**（`s6/W3-data-balance`） | DeepSeek 4.1 Flash | **有条件通过** | 五形态 × 六段普攻帧表（`28/30/32/34/36/44`、节拍 `[19,21,22,24,26,32]`、前踏 `20..54 px`）与齐腰舞台配置（`ground=514`, `ground_world_height=468`, `height=700`）均准确生效；但 `knockback` 字段（`[16,0]..[38,-4]`）在引擎侧尚未消费，需联动 `W4` 接线。 |
| **`W4`**（`s6/W4-core-combat-training`） | Codex 6.2 Sol | **不通过（打回）** | 踏步普攻 `ease-out` 曲线、骨盆原点距离驱动跑步、真 · BVN 无限训练模式（`1.0 HP` 锁血、极速回血回气、`F2` 开关、`F3/F5/F6/F7` 就地切换）均准确兑现。**打回要求（【严重 2】）**：① 对已配备 `W2`/`Stage5C` 原生刀弧的 `NORMAL_SLOTS`（`j1..j5`）在 `scripts/battle/vfx_renderer.gd::SWING_SPECS` / `on_melee_swing` 收敛或关闭巨型 Stage 5B 覆盖特效（蝴蝶翼/翠绿巨扇/巨鬼手），仅保留克制的命中火花与 `j6` 震尘；② 在 `arena.gd::resolve_strike()` 将 `move.knockback` 写入 `hit` 字典，并在 `fighter.gd::take_hit()` 使 `砍1..砍5` 产生匹配击退，消除胸贴胸硬挤。 |
| **`W5`**（`s6/W5-camera-wide`） | MiniMax-M4 | **通过（附一般项）** | `ZOOM_NEAR=0.78` / `ZOOM_FAR=0.68`、26px 水平死区 + 临界阻尼弹簧闭式解、`y=480` 地板锁定、底部零黑边及 `14,400` tick 镜头隔离压测全部通过。**【一般 2】** 远距 `sep900`（`z=0.70`）下因 `wangting-mid.png` 不随 `projection` 缩放且 `draw_stage_layers()` 地面防黑边下限为 `600 px`，石柱宝珠相对人物高度回升至 `0.988x`。 |
| **`W6`**（`s6/overhaul-rc`） | Codex 6.2 Sol | **不通过（打回）** | 合包、W1 步幅校准、W2 归一化、重录 `G1~G6` 及候选 PCK 14/15 门禁构建均严谨通过。**打回要求（【严重 3】）**：`D:\Lehaao\Desktop\宿命决战_王庭之役_最新正式版EXE\FateCourtDuel.pck` 已被脏预览工作树 `s6-play-preview`（停留在 `b553d2e`）静默覆盖回退为旧 `R1-rc` 包；请清理 `s6-play-preview` 并修复 `一键导出并试玩最新正式版EXE.ps1` 的脏树静默跳过缺陷，在 `W1`/`W4` 修复后再重新导出并校验桌面 SHA-256。另需同步更新 `tools/qa-locomotion.gd` 与 `tools/metrics-report.py` 的 `M2/M3/M4/M5/M6` 口径。 |

---

## 二、数字门禁复核（独立复跑全量结果）

### 2.1 核心脚本与 15 项发行门禁复核
以下均为 W7 在 `s6/overhaul-rc` 与 W6 候选包 `evidence\W6\Windows\FateCourtDuel.pck` 上独立复跑的实测结果（对比桌面被覆盖包的结果见 `desktop-pck-audit.json`）：

| 检查项 | 复跑命令 / 对象 | 实测结果 | 退出码 | 通过? |
| :--- | :--- | :--- | :---: | :---: |
| **标准对局（连续两轮）** | `tools/qa-golden-match.gd -- verify tools/golden` | 两轮均 `G1~G6` 合计 `4,800/4,800` tick 逐帧 `MATCH`（[golden-verify.txt](golden-verify.txt)） | `0 / 0` | **是** |
| **镜头隔离压测** | `tools/qa-camera-isolation.gd -- tools/golden` | `near-hard-follow` / `far-soft-lag` / `frozen-deadzone` 3 组共 `14,400` tick `failed=0`（[camera-isolation.txt](camera-isolation.txt)） | `0` | **是** |
| **180s Hard AI 压测** | `tools/qa-stage5c-hard.gd` | `180,011 ms` / `10,814` 物理步 / `9,244` 模拟步 / `0` 崩溃，双种子 `1,800t` 确定性 `MATCH`（[hard-stress.json](hard-stress.json)） | `0` | **是** |
| **发行包六段节拍** | `qa-stage5c.gd --require-stage5c-assets`（W6 PCK） | 五形态 `60Hz == 4Hz == [19,21,22,24,26,44]`，合计 `156t`，`STAGE5C_ENGINE_PASS`（[stage5c-runtime.txt](stage5c-runtime.txt)） | `0` | **是** |
| **发行包 45 组身高** | `qa-stage5c-scale.gd`（W6 PCK） | `45/45` 通过，最大高度偏差 `1.12% <= 5%`，`STAGE5C_SCALE_PASS`（[stage5c-scale.txt](stage5c-scale.txt)） | `0` | **是** |
| **Stage 5D 十五项门禁** | `audit-stage5d-anti-slop.py --pck <W6 PCK> --require-pck` | **14/15 阻断门禁全绿**（PCK `142.73 MiB <= 2048 MiB`）；Gate 13 按 D3 降级为警告（[audit-w6-pck.json](audit-w6-pck.json)） | `0` | **是** |
| **桌面现存 EXE 核查** | `audit-stage5d-anti-slop.py --pck <Desktop PCK>` | **11/15 FAIL**：桌面 `FateCourtDuel.pck` 实为旧 `R1-rc`（缺 15 张 W2 图集、节拍 `[15..18]t`、Gate 11 偏差 `50%`）（[desktop-pck-audit.json](desktop-pck-audit.json)） | `1` | **否（严重 3）** |

### 2.2 T1 指标（`M1~M7`）脚本读数 vs 标点真值双轨对照表
数据源：独立运行 `tools/qa-locomotion.gd` 采集 11 场景 `2,240` tick（[metrics.json](metrics.json)）与 `metrics-report.py`（[metrics-compare.md](metrics-compare.md)），并用 Python 对骨盆/接地标点做真值拆解（[landmark-true-metrics.json](landmark-true-metrics.json)）：

| 指标 | 基线（T1） | W7 原始脚本实测 | 标点/镜头扣减后真值 | 目标阈值 | 判定与说明 |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **M1 站立 vs 跑步高差** | `-3.75%`（走矮） | 跨动作派生 `+1.10%`<br>S1: `fy -0.57%` / `lg -0.55%` / `lg3 -0.55%` | 同左（均在 `±0.6%` 内） | `<= 3%` | **通过** |
| **M2 帧间身高跳变** | `17.26%` | 最大 **`28.78%`**（`S2_fy` `砍5#6→#7`） | `S1` 跨动作 `0.57%–1.68%`；`S2` `站立→砍1` **`2.84%`**，`S2_lg` `砍6#15→站立` **`11.33%`** | `<= 2%` | **部分未达标**：`S2` 同动作峰值系刀光计入 `used_rect`，但 `S2_lg` 收势跨动作 `11.33%` 实锤超标 |
| **M3 根点水平抖动 RMS** | `19.07–19.89 px` | `3.58–3.66 px`（max `14.84`） | **骨盆锚点扣镜头平移 RMS = `0.376 px`**（max `0.95 px`） | `<= 1.0 px` | **骨盆引擎达标**（脚本漏减 `Δround(camera)*z` 且用 bbox 中心） |
| **M4 跑步垂直起伏 PP** | `9.40–9.57 px` | `12.92–13.07 px` | **12 接地帧 `0.05 px`**（`y=480.46..480.50`）；腾空帧抬腿致全周期 `13px` | `<= 4 px` | **接地完全贴地**（腾空帧按 W1 规格高于 `236px`） |
| **M5 步幅比** | `3.82–5.24` | **`0.00`**（分母归零回落） | `fy` **`1.002`**（`306.16/305.45`）、`lg/lg3` **`1.000`**（`302.08/301.97`） | `[0.9, 1.1]` | **实机零滑步达标**（脚本需改读 `contact_foot`） |
| **M6 屏幕占比（sep300）** | `0.1872` | `0.1563`（`sep120/600/900 = 0.1573/0.1491/0.1419`） | `93.8 / 600 px`（符合 `0.78` 宽视野约 `15%` 设计） | 约 `0.15` | **视觉通过**（`metrics-report.py --strict` 因写死旧 `0.17–0.19` 退 `1`） |
| **M7 镜头稳定性** | `0.00 px / 0.0038` | `Δcam=2.23`（前 10t 收敛）/ 稳态 `0.00`，`Δzoom=0.0040` | 稳态完全静止，`ZOOM_STEP_MAX=0.004` 生效 | 稳定无抖 | **通过** |

---

## 三、多模态实机画面与手感逐帧评审

### 【严重 1 · 打回 `W1`】跑步折返（Turn）连续 2 帧 180° 朝向反跳（“太空步”倒退滑行）
- **实机表现**：审阅 `handoff/W6/preview/S1.mp4` 右侧 W6 画面（`60 FPS`），`f=040..062` 向右起跑与疾奔平稳流畅；在 `f=063` 玩家松 `D` 按 `A` 向左折返，角色切入 `E-fy-move-trans#9` 并正确面朝左，但紧接着 **`f=064`（`#12`）与 `f=065`（`#15`）人物突然 180° 反跳回面朝右，背对左侧前进方向倒退滑行 2 帧**，至 `f=066` 切入 `E-fy-run#0` 时又瞬间 180° 跳回面朝左。
- **根因定位**：核查全部五形态 `assets/sprites/enhanced/E-{fy,fy2,lg,lg2,lg3}-move-trans.png`，格 `0..9` 全部画成朝右（`+1`），而格 `10..15` 在原图内被画成了**朝左（`-1`）**。`scripts/battle/locomotion_controller.gd::step()` 按规格书在折返 3 tick（`TURN_CELLS=[9,12,15]`）已将 `f.face` 置为 `-1`，导致渲染层对格 `#12`、`#15` 再次水平镜像（负负得正回朝右）。
- **证据截图**：[issue-01-s1-turn-moonwalk.png](issue-01-s1-turn-moonwalk.png)

### 【严重 2 · 打回 `W4` / VFX】普攻被 Stage 5B 巨型旧特效糊满全屏遮蔽 `W2` 新动作，且 `砍1..砍5` 击退未接线导致贴脸顶牛
- **实机表现**：
  1. **旧特效严重遮挡新动作**：`W2` 的 15 张图集（如 `E-fy-j1..j5`）本身已具备清晰的“蓄劲→踏步→血月/指剑/龙爪挥斩→定架”四拍表现，但 `S2_combo.mp4` 中 `scripts/battle/vfx_renderer.gd::SWING_SPECS` 仍在普攻每段上叠加 `210×196` 至 `304×272` 世界 px（达角色身高的 `1.7x–2.2x`）的 Stage 5B 杀招特效——`f=088..094`（砍3）爆出整屏荧光绿蝶翼（春剪）、`f=118..124`（砍4）爆出翠绿巨扇（夏扇）、`f=148..154` 与 `f=184..190`（砍5/砍6）爆出巨型紫金鬼手，完全淹没人物动作与原生血月刃弧。
  2. **缺乏一进一退推挤呼吸感**：虽然 `fighter.gd::advance_normal_step()` 实现了 `ease-out` 踏步与 `pushbox` 对半推挤（`S2_fy` 累计推进 `115.10 px`），但 `W3` 配置的 `砍1..砍5` `knockback` 未被 `arena.gd::resolve_strike()` 传入 `hit` 字典，且 `fighter.gd::take_hit()` 对 `knockback <= 22.0` 不生效，导致 `f=064..208` 双方始终 0 间隙胸贴胸死顶。
- **证据截图**：[issue-02-s2-vfx-obscure-and-push.png](issue-02-s2-vfx-obscure-and-push.png)

### 【严重 3 · 打回 `W6`】桌面正式版 `FateCourtDuel.pck` 已被脏预览工作树静默覆盖为旧版 `R1-rc`
- **实机/文件证据**：桌面目录 `D:\Lehaao\Desktop\宿命决战_王庭之役_最新正式版EXE\FateCourtDuel.pck`（`LastWrite=2026-12-07T07:10:41`）SHA-256 为 `3611D50E...`，正是旧版 `R1-rc`（`capture.json` 中的 `baseline_pck_sha256`），而非 W6 候选包 `63DC908D...`。原因是 `D:\游戏开发\Stage5D-final\s6-play-preview` 残留未跟踪 `.import`/`.uid` 停留在 `b553d2e`，`一键导出并试玩最新正式版EXE.ps1` 见工作树非空便静默跳过切分支，重新导出了旧版覆盖桌面。
- **证据文件**：[desktop-pck-audit.json](desktop-pck-audit.json)

### 【一般 1 · `W1`】五形态跑步图集上半身 16 帧静态冻结 & Gate 13 警告
- 抽检 `handoff/W1/{fy,fy2,lg,lg2,lg3}-run.gif`：五形态发色、服饰与头身比例忠实还原原版，下肢 `140 px` 大步幅迈开且 `S1.mp4` 持续跑步期间（`f=072..096`）骨盆平稳、脚底贴地无滑步；但全部 5 个形态的头肩、双臂与长发在 16 帧间几乎完全静止，动态表现略显僵硬。另 Gate 13 提示 `E-fy-run`/`move-trans` 长发连入头骨扫描（`0.342–0.372`）及龙公新版图集未刷新 `tools/stage5d-head-review.json` 哈希。
- **证据截图**：[issue-03-w1-static-upper-body.png](issue-03-w1-static-upper-body.png)

### 【一般 2 · `W5` / `W3`】`0.78` 宽视野与齐腰比例达标，远距 `sep900` 石柱相对回升
- `sep300.png`（`z=0.775`）、`sep600.png`（`z=0.7375`）、`sep900.png`（`z=0.700`）三张截图地板严锁 `y=480`，顶部远景宏阔、底部零黑边，栏杆横栏实测 `44.0 px` 精准处于方源齐腰高度（`0.473x / 0.497x / 0.524x`）。但因栏杆与石柱绘制于不乘 `projection` 的 `wangting-mid.png` 且 `camera_rig.gd::draw_stage_layers()` 的防黑边下限 `600 px` 钳制了前景高度，远距 `sep900` 时石柱宝珠顶高由 `0.914x` 回升至 `0.988x`。
- **证据截图**：[issue-04-stage-zoom-proportion.png](issue-04-stage-zoom-proportion.png)

### 【一般 3 · `T1` / `W6` 工具链】`qa-locomotion.gd` 与 `metrics-report.py` 测量口径滞后
- `qa-locomotion.gd` 的 `M2` 未优先使用 `foot_anchor.y - head_top.y`、 `M3` 漏减镜头整数平移、 `M4` 混入腾空帧、`M5` 仍用已固定为 `128` 的 `sample.foot.x` 导致回落 `0.00`；`metrics-report.py --strict` 仍按旧 `0.17–0.19` 校验 `sep300` 屏占比。

### 【建议 1 · `W4`】训练面板 `F6` 切气档位瞬间显示 `299气` 微瑕
- `training.mp4` `f=430` 按 `F6` 切换气量档位时，左上角训练面板文本短暂显示 `F6:299气`（底部气槽与自动回气均正常至 `300`），建议对齐切换帧的 UI 文本显示。

### 【通过亮点 · `W4`】真 · BVN 无限训练模式实机表现优异
- 逐帧审阅 `training.mp4`：① `f=010..030` `F2` 开关单帧步进与句点单步精准可靠；② `f=046` 陪练被预置 `15 HP` 击中后稳定锁在 `1.0 HP` 不死不触发变身，停手后 `f=139..161`（仅 `22 tick / 0.37s`）极速回满 `1000 HP`；③ `f=180` 释放 300 气万我大手印归零后，`f=277`（`38 tick / 0.63s` 后）自动回满 3 格 `300 气`；④ `f=430` 同帧触发 `F3/F5/F6/F7` 就地切换为白发方源 `fy2` 与防御状态，**全程零重刷黑屏**。
- **证据截图**：[pass-01-training-bvn-verify.png](pass-01-training-bvn-verify.png)

---

## 四、返工闭环最小改动清单（供调度派发）
1. **派 `W1`**：将 `E-{fy,fy2,lg,lg2,lg3}-move-trans.png` 格 `10..15` 水平翻转朝右（`+1`）并同步更新对应 JSON 锚点 `x = 256 - x`（可选补强上身摆臂与 `stage5d-head-review.json`）。
2. **派 `W4`**：① 对 `NORMAL_SLOTS`（`j1..j5`）在 `vfx_renderer.gd` 关闭/收敛 Stage 5B 巨型 `SWING_SPECS` 覆盖特效，释放 `W2` 原生刃弧；② 在 `arena.gd::resolve_strike()` 与 `fighter.gd::take_hit()` 接通 `move.knockback`；③ 微调 `E-lg-j6#15` 收势高度及训练面板 `F6` 读数。
3. **派 `W6`**：清理 `s6-play-preview` 并修复 `一键导出并试玩最新正式版EXE.ps1` 脏树静默跳过问题，合包重录后同步桌面 EXE 并校验 `SHA-256`。
