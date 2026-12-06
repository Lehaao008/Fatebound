# Fatebound · 宿命决战

> 基于《蛊真人》世界观的 2D 横版格斗同人小游戏，Godot 4 实现。
> 引擎内的项目名是「宿命决战 · 王庭之役」，英文代号 **Fatebound**。

状态：**开发中，暂时还玩不了**。仓库里是可以编译运行的工程源码，但**没有提供下载版** —— 想看效果需要自己装 Godot 4.7.2 打开 `project.godot`。等主要系统收尾后会发布 Windows 试玩版，见下方「发布计划」。

---

## 这是什么

一场 800×600 的像素横版对决：两名角色、同一套招式数据、判定框和受击反馈都由数据驱动，
美术资源、招式帧、VFX 覆盖率和关键帧锚点（`head_top` / `foot_anchor`）都有脚本逐张校验。

- 双人本地对战（1P 键盘左半区，2P 小键盘）
- 人机对战（AI 出招节奏与难度由 `data/ai-rates.json` 控制）
- 训练场（无限血、假人切换、逐帧步进）
- 对局回放（记录每帧输入与状态，可重播、可导出日志）
- 逐帧体检脚本（`tools/` 下几十个 Python / GDScript 校验器，出 Markdown 报告）

## 怎么玩（默认键位）

| 动作 | 1P | 2P |
| --- | --- | --- |
| 向上 / 防御 | `W` / `S` | `↑` / `↓` |
| 向左 / 向右 | `A` / `D` | `←` / `→` |
| 普攻 | `J` | 小键盘 `1` |
| 跳跃 | `K` | 小键盘 `2` |
| 瞬步 | `L` | 小键盘 `3` |
| 远程 | `U` | 小键盘 `4` |
| 必杀 | `I` | 小键盘 `5` |
| 助攻 | `O` | 小键盘 `6` |

公共键：`Esc` 菜单/返回、`F11` 全屏、`F2` 逐帧步进、`F5` 训练跳数切换、`F7` 切换假人。
键位可以在游戏内的键位设置里改，改完会写进配置。

## 怎么运行

需要 **Godot 4.7.2**（`gl_compatibility` 渲染后端）。

```bash
# 用编辑器打开
godot --path . --editor

# 直接跑
godot --path .
```

导出 Windows 版：

```powershell
./build.ps1 -Godot "D:/path/to/Godot_v4.7.2-stable_win64_console.exe" `
            -Template "D:/path/to/windows_release_x86_64.exe"
```

## 目录结构

| 路径 | 内容 |
| --- | --- |
| `main.tscn` / `arena.gd` | 主场景与对局循环（输入、菜单、键位、回合） |
| `fighter.gd` | 角色：状态机、招式推进、受击 |
| `timeline.gd` / `match_replay.gd` | 帧时间线与回放 |
| `combat_audio.gd` | 音效调度 |
| `scripts/battle/` | 战斗子系统：摄像机、AI、判定反馈、连段节奏、VFX、姿态解析 |
| `data/*.json` | 招式表、角色帧数据、缩放表、AI 节奏、音效清单、VFX 覆盖率 |
| `assets/sprites/` | 角色图集与增强特效图集 |
| `art/` | 原始像素美术与处理产物 |
| `audio/` | BGM 与音效素材 |
| `shaders/` | 画面后处理与特效着色器 |
| `tools/` | 校验/测量脚本（Python + GDScript），出 Markdown 报告 |
| `docs/`、`Stage*.md` | 各阶段设计与验收记录 |
| `handoff/` | 阶段交接文档与测量数据 |

## 技术要点

- 分辨率 800×600，`canvas_items` 拉伸 + `keep` 比例，像素过滤最近邻
- 物理 tick 60 Hz，招式推进按帧而非按时间，回放逐帧可重演
- 招式/帧/缩放/摄像机参数全部落在 `data/*.json`，改数值不用改代码
- 关键帧锚点与 VFX 覆盖率有自动校验，缺素材或帧错位会被脚本拦下

## 开发进度

| 阶段 | 内容 | 文档 |
| --- | --- | --- |
| Stage 3C | 美术门禁与像素规范 | `Stage3C.md` |
| Stage 4B / 4C / 4D | 战斗手感、镜头、音效 | `Stage4B.md`、`Stage4C.md`、`Stage4D.md` |
| Stage 5A / 5B / 5C | 特效覆盖、逐帧回放、回归门禁 | `Stage5A.md`、`Stage5B.md`、`Stage5C.md` |
| Stage 5D | 主引擎底座与角色投影统一 | `Stage5D.md` |

## 发布计划

- [ ] Stage 5D 收尾，打第一个 tag `v0.1`
- [ ] `build.ps1` 导出 Windows 版，挂到 GitHub Releases —— 粉丝下载双击就能玩
- [ ] 之后考虑 Web 版（Godot 4 的 Web 导出需要 COOP/COEP 隔离头，GitHub Pages 不能自定义响应头，要配合 service worker 方案）

在第一个 Release 出来之前，仓库对围观者是「能看不能玩」的状态。

## 围观与反馈

仓库是公开的：**任何人都能浏览代码、下载、克隆，只有仓库所有者能推送。**
想改的话请 fork 到自己账号、改完提 Pull Request，合并与否由作者决定。

发现 bug 或手感问题，开 Issue 附上「角色 + 招式 + 复现步骤」最快。

## 授权

引擎与自写代码、数据按 `LICENSE-BVN.txt`（GPL-3.0）发布。
第三方美术/音频素材版权归各自原作者，仅用于同人非商业用途；如需商用请自行替换素材。
