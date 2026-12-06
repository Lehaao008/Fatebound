# 任务 T1（后半）· 指标汇总对比脚本

## 任务 T1

- **分支 / 最后提交**：`s6/T1-metrics`，见 `git log -1`（提交信息 `T1: add metrics-report.py markdown metrics reader`）。基线 tag `stage5d-baseline`（`717d901`），T0 的 `cfb6bc7` 已在分支上。

### 改了哪些文件（逐个列出，说明每个文件为什么改）

| 文件 | 类型 | 为什么改 |
| --- | --- | --- |
| `tools/metrics-report.py` | 新增 1642 行，纯标准库 | 任务本体：读测量 JSON 出 Markdown 体检表；给两个 JSON 出逐项对比表 + 增量 + 判定。`--png` 时才惰性 import matplotlib，没装就只出 Markdown。 |
| `handoff/T1/make-fixture.py` | 新增 | `handoff/T1/baseline.json` 还不存在（见「已知问题」1），没有真实数据可跑。这个生成器按任务书 §2 的 JSON 契约造两份**合成样本**（`meta.tag = synthetic-fixture`），用来验证脚本的解析、指标重算、对比逻辑和渲染，不冒充实测。 |
| `handoff/T1/check-error-paths.py` | 新增 | 错误路径自测：造 4 个坏样本（截断 JSON、顶层数组、空场景、缺场景/缺字段/tick 倒退），断言退出码 2/2/0/0/1/2，跑完删干净。否则「坏输入不会崩」这句话没法复现。 |
| `handoff/T1/synthetic-fixture.json` | 新增 | 合成基线样本：11 个固定场景 / 2160 tick / 每角色 5 种动作；故意保留基线缺陷（站立与跑步的身高来源不同、跑动时根点用 bbox 中心）。 |
| `handoff/T1/synthetic-fixture-after.json` | 新增 | 合成「T4+T5 之后」样本：同一份 tick 数据，只把身高来源统一、根点改脚底锚点、整体缩放 ×0.8。用来验证对比表的增量和判定方向。 |
| `handoff/T1/synthetic-report.md` | 新增 278 行 | 单文件模式的产物样例（13 节：结论速览 / 验收指标 / M1–M7 / 场景明细 / 契约自洽 / summary 交叉核对 / 复现）。 |
| `handoff/T1/synthetic-compare.md` | 新增 136 行 | 双文件模式的产物样例（5 节：结论速览 / 逐项对比 / 场景结构差异 / 契约检查 / 复现）。 |
| `handoff/T1/png/metrics-m1-world-height.png` | 本地产物（38 KB） | `--png` 产物：按角色×动作的 M1 中位数分组柱。仓库 `.gitignore` 忽略 `handoff/**/*.png`，所以不进提交，随时可重建。 |
| `handoff/T1/png/metrics-m6-screen-ratio.png` | 本地产物（26 KB） | `--png` 产物：S4 四个间距的 M6 柱图，带 0.17~0.19 目标带。同上，不进提交。 |
| `handoff/T1-Report.md` | 新增 | 本文件。 |

没有改任何 `.gd`、任何 `data/*.json`、任何 `res://` 资源；`tools/qa-locomotion.gd` 不在本任务的可写范围，也没碰。

### 删了哪些旧路径

无。调试期间在 `handoff/T1/` 下自建的临时脚本（`_debug_m5.py`、`_debug_chart.py`、`_make_broken.py`）和 `handoff/T1/_broken/` 坏样本目录已删除，未进提交；`_broken/` 现由 `check-error-paths.py` 按需重建并清理。

### 验收指标

任务书 §4 的验收是「跑出 `baseline.json` + 一张人能看懂的汇总表」，外加两条官方合理性检查。**真实基线 JSON 尚未存在**（T1 前半未交付），所以下面分别列「脚本层面」和「真实数据层面」两段，不把合成样本的数当成实测验收。

#### A. 脚本层面（本任务能自己负责的部分）

| 指标 | 基线值 | 目标 | 实测值 | 通过? |
| --- | --- | --- | --- | --- |
| 单文件模式出 Markdown 体检表 | 无（新脚本） | 七个指标 M1–M7 各有 min/中位/max | 13 节，M1–M7 全覆盖，另加派生量与场景明细 | ✓ |
| 双文件模式出对比表 + 增量 | 无 | 逐项 delta、百分比、单位、判定 | 逐项 29 行，改善 10 / 恶化 6 / 持平 4 / 新增缺失 0 / 仅记录 8 | ✓ |
| 契约检查（11 场景、每 tick 13 个字段） | 无 | 缺项能报出来 | 合成样本 8/8 通过；删场景/删字段/删 `summary.M7` 的坏样本全部标 ✗ | ✓ |
| `summary` 与逐 tick 重算交叉核对 | 无 | 偏差要点名 | 合成样本「一致」；旧版 M5 循环数估算错了 2 倍时能查出 3 处偏差 | ✓ |
| 官方检查 ① S1 的 M3 最大值 > 10 px | 无真实基线 | > 10 px | 82.60 px（合成基线 lg） | ✓（脚本层面；真实值见 B 段） |
| 官方检查 ② S4 sep300 的 M6 ∈ 0.17~0.19 | 无真实基线 | 0.17~0.19 | 0.1851（合成基线，111.0 / 600 px） | ✓（脚本层面；真实值见 B 段） |
| 退出码可用作 CI 门 | 无 | 契约失败/官方检查失败可失败 | 默认 0；`--strict` 时 1；读不了文件 2 | ✓ |
| 标准对局逐帧一致 | `stage5d-baseline` 录的 6 个场景 | 一致 | 6/6 MATCH | ✓ |
| 不改模拟层 | — | 0 处 | 只新增 1 个 py + `handoff/` | ✓ |

#### B. 真实数据层面（等 `handoff/T1/baseline.json` 落地后回填）

| 指标 | 基线值 | 目标 | 实测值 | 通过? |
| --- | --- | --- | --- | --- |
| M3 根点抖动最大值（S1） | 待测 | > 10 px | 待测 | 待测 |
| M6（S4 sep300） | 待测 | 0.17~0.19 | 待测 | 待测 |
| M1 站立 vs 跑步的身高中位数 | 待测 | 同源后可对齐 | 待测 | 待测 |
| M2 帧间身高跳变最大值 | 待测 | 越小越好（基线应当很大） | 待测 | 待测 |

拿到 `baseline.json` 后一条命令回填：

```bash
python tools/metrics-report.py handoff/T1/baseline.json --out handoff/T1/baseline-report.md
```

#### 附：合成样本上 M1–M7 的实际读数（仅证明脚本算得出来，不代表游戏）

| 指标 | 合成基线 | 合成「T4+T5 后」 | 说明 |
| --- | --- | --- | --- |
| M1 世界身高中位数（站立 / 走） | 119.62 / 113.45 px | 120.01 / 121.99 px | 基线走比站立矮 6.2 px，改后对齐 |
| M2 帧间跳变最大值 | 7.91%（走→站立） | 2.12%（跳→跳） | 过渡跳变消失 |
| M3 根点抖动最大值 | 82.60 px（lg） | 20.52 px（fy） | 基线跑动时根点在画面里滑 |
| M4 垂直起伏峰峰值 | 5.29 / 5.19 / 5.16 px | 5.68 / 5.57 / 5.55 px | 合成样本没有贴地约束，仅供参考 |
| M5 步幅比（近似） | 7.12 / 5.34 / 5.79 | 7.89 / 8.03 / 8.08 | 同上 |
| M6 screen 比（sep300） | 0.1851 | 0.1871 | 都在 0.17~0.19 |
| M7 镜头/缩放突变（sep120） | Δcamera 3.3600、Δzoom 0.0032 | 同 | 合成样本的 S4 镜头是插值收敛的 |

### 运行的命令和退出码

| 命令 | 退出码 | 结果 |
| --- | --- | --- |
| `python handoff/T1/make-fixture.py` | 0 | 写出两份合成样本（2160 tick / 11 场景） |
| `python tools/metrics-report.py handoff/T1/synthetic-fixture.json --out handoff/T1/synthetic-report.md` | 0 | 278 行体检表；契约 8/8、官方 2/2、summary 一致 |
| `python tools/metrics-report.py handoff/T1/synthetic-fixture.json handoff/T1/synthetic-fixture-after.json --png handoff/T1/png --out handoff/T1/synthetic-compare.md` | 0 | 136 行对比表 + 2 张 PNG |
| `python tools/metrics-report.py handoff/T1/synthetic-fixture.json handoff/T1/synthetic-fixture-after.json --out handoff/T1/synthetic-compare.md --strict` | 0 | 契约与官方检查全过，`--strict` 不拦 |
| `python handoff/T1/check-error-paths.py` | 0 | 7 条断言全过：截断 JSON → 2、顶层数组 → 2、空场景 → 0、缺场景/缺字段 → 0、同一样本加 `--strict` → 1、三个输入 → 2、正常样本加 `--strict` → 0 |
| `Godot_v4.7.2-stable_win64_console.exe --headless --script tools/qa-golden-match.gd -- verify tools/golden` | 0 | 6 个场景全 MATCH |

### 标准对局结果

**逐帧一致。** 6 个场景 `G1..G6` 全部输出 `MATCH`（`simulation_ticks` 分别为 720/684/720/712/604/966，与录制时一致；`dash_entries`、`super_freeze`、`damage` 都复现）。本任务只新增一个 Python 阅读器和一个 `handoff/` 目录，没有触碰 `main.tscn`、`scripts/**`、`data/**`，所以不申请重新录制。验收命令：

```bash
godot --headless --script tools/qa-golden-match.gd -- verify tools/golden
```

### 已知问题 / 给其他任务的接口请求

1. **缺 `handoff/T1/baseline.json`（阻塞真实验收）**。`tools/qa-locomotion.gd` 不在本分支，T1 前半还没交付，所以真实基线跑不出来。请求：T1 前半交付后，按它自己文档里的采数命令跑一遍（11 个场景），把产物落在 `handoff/T1/baseline.json`，再跑
   `python tools/metrics-report.py handoff/T1/baseline.json --out handoff/T1/baseline-report.md`。
   脚本会自己检查 11 个场景名是否齐、每 tick 的 13 个字段是否齐，缺什么在「契约检查」一节点名，不用人对契约。
2. **M5 是近似值**。T3 的 `contact` 标注还没有，脚本按任务书允许的方式用 `foot_anchor` 的 x 极差 × `scale` 近似，报告里每行都写了「（近似）」。T3 交付后要换成真步幅，改动点只有 `compute_m5()` 一处，接口是每 tick 里多一个 `contact` 布尔或脚 landmark 编号。
3. **M3 的根点用的是 `bbox_screen` 水平中心**。契约里没有单独的 `root_screen_x` 字段，而 `scr()` 里那 400 是写死的，所以只能退一步用 bbox 中心当根点估计。若 T1 前半愿意在每 tick 多记一个 `root_screen_x`（`400+(x-camera)*zoom` 的结果），脚本会自动优先用它，对比会干净很多 —— 这是接口请求，不是本任务能改的文件。
4. **总结区与重算不一致时以重算为准**。`summary` 只用来交叉核对：`scenarios` 里逐 tick 重算出的值才是唯一真相，差值超过容差就在「summary 交叉核对」一节标「不一致」并列出偏差。理由：T1 前半的统计口径和我的可能不同（谁算 transitions、谁剔 idle），但逐 tick 原始数据不会有两套。
5. **`--png` 需要 matplotlib**（本机 3.11.2，已验证中文正常）。没装时只跳图并在 stderr 说明，Markdown 照出，退出码不受影响。
6. **M1 的横向对比排除 S4**。S4 是固定间距取景，人物可能被整体缩小，把它的 M1 跟 S1 放一起比会得出「人物变小了」的假结论；`metric_rows()` 里对 S4 只记录不判定方向。

### 复现

```bash
cd <仓库根>
python handoff/T1/make-fixture.py
python tools/metrics-report.py handoff/T1/synthetic-fixture.json --out handoff/T1/synthetic-report.md
python tools/metrics-report.py handoff/T1/synthetic-fixture.json handoff/T1/synthetic-fixture-after.json \
    --png handoff/T1/png --out handoff/T1/synthetic-compare.md
```

脚本不联网、不读写仓库以外路径、不需要 Godot；`python 3.15.0` 上跑过。重跑这几条命令，`synthetic-fixture*.json` 与两份报告只有 `generated_at` / 报告时间行会变，tick 数据与所有指标逐字节一致（`git diff` 只剩时间行），生成器是确定性的。
