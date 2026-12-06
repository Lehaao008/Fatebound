<div align="center">

<img src="art/poster.png" alt="Fatebound 宿命决战" width="760" />

# 宿命决战 · 王庭之役（Fatebound）

**基于《蛊真人》世界观的 2D 像素横版格斗同人作品 · Godot 4 引擎打造**

*「早岁已知世事艰，仍许飞鸿荡云间。」*

![Engine](https://img.shields.io/badge/Godot-4.7.2%20(gl__compatibility)-478cbf?logo=godot-engine&logoColor=white)
![Simulation](https://img.shields.io/badge/Simulation-60Hz%20Fixed%20Frame-crimson)
![License](https://img.shields.io/badge/Code%20License-GPL--3.0-blue)

</div>

---

## 游戏简介

**《宿命决战 · 王庭之役》（Fatebound）** 是一款致敬经典 BVN（死神 VS 火影）手感的 2D 横版像素格斗游戏。游戏还原了《蛊真人》中的两位核心宿命强者——**古月方源** 与 **龙公** 的多形态巅峰对决，并围绕 **60Hz 固定帧模拟** 打造了完整的目押/节奏连段、弹反、拼刀、破防、暗屏杀招演武与 3200px 无缝滚动战场。

### 当前可玩内容与核心特色

- **双雄五形态切换作战**
  - **方源（`fy` → `fy2`）**：黑发魔尊形态（月刃血弧、定仙游、万我第一式·大手印、逆流河水弹反）与白发尊者二阶段（五指拳心剑、剑浪三叠、魂印斩）。
  - **龙公（`lg` → `lg2` → `lg3`）**：天庭镇守形态（撼世龙锤、龙啸波、气盖山河）、龙人变身形态（龙门崩界）与最终 **三气归来** 形态（白金雷霆九击终焉）。
- **硬核 BVN 格斗系统**
  - **固定节拍 6 段普攻连段**：预输入缓冲与固定出招节拍解耦，告别无脑乱按加速，每段普攻拥有独立起手、顿帧与收招过渡。
  - **暗屏绝杀演武（`BlackBackView`）**：100 气超必杀 `28 tick` 战术定格、300 气终极大招 `46 tick` 全屏斜切 + 专属特写立绘横幅，配合三段式慢放 `512×512` 像素巨型特效。
  - **攻防博弈机制**：支持 **拼刀 / 对波震荡（Clash）**、**护盾破防（Guard-Crush）**、**版边弹墙追击（Wall-Bounce）**、**480px 长距瞬步 & 100 气受击替身**，以及纯程序化分层打击音效合成。
  - **双大像素舞台**：`王庭 · 宿命高台` 与 `天庭 · 云海神殿` 均支持 3200px 宽幅无缝卷轴与 1:1 地面像素锁定。
- **游戏模式**
  - **人机对决**（含 Easy / Normal / Hard 三档 AI）
  - **同屏双人本地对战**
  - **训练模式**（无限气/回血、假人状态切换、逐帧步进）

---

## 操作按键（默认键位，可在游戏内「设置与改键」自定义）

| 动作 | 1P（左半区） | 2P（小键盘） |
| --- | :---: | :---: |
| 移动 / 蹲防 | `W` `A` `S` `D` | `↑` `←` `↓` `→` |
| 普攻（6 段连击 / 方向派生） | `J` | 小键盘 `1` |
| 跳跃 / 二段跳 | `K` | 小键盘 `2` |
| 瞬步（`L` 长距突进 / `S+L` 绕背 / 受击替身） | `L` | 小键盘 `3` |
| 远程 / 弹反（`U` / `SU` / `WU`） | `U` | 小键盘 `4` |
| 必杀 / 超必杀（`I` / `WI` / `SI`） | `I` | 小键盘 `5` |
| 召唤助攻 | `O` | 小键盘 `6` |

> 公共热键：`Esc` 暂停/返回 · `F11` 全屏切换 · `F2`（训练模式）逐帧步进 · `F5` / `F7` 训练假人控制

---

## 快速运行与打包

### 1. 直接试玩（Windows 用户）
- 若你已下载 [Releases](../../releases) 中的 Windows 发行压缩包，解压后直接双击 **`FateCourtDuel.exe`** 即可游玩。
- 若你是本地开发者，直接用 **Godot 4.7.2**（`gl_compatibility` 渲染后端）打开根目录 `project.godot` 并按 `F5` 运行。

### 2. 命令行运行与导出 Windows 包
```powershell
# 设置本机 Godot 4.7.2 与导出模板路径
$env:GODOT = "D:/path/to/Godot_v4.7.2-stable_win64_console.exe"
$env:GODOT_TEMPLATE = "D:/path/to/windows_release_x86_64.exe"

# 直接启动游戏
& $env:GODOT --path .

# 导入资源并导出 Windows 发行包
& ./build.ps1
```

---

## 工程目录与架构

| 路径 | 说明 |
| --- | --- |
| `main.tscn` / `arena.gd` | 主场景与核心对局循环、菜单、HUD 与输入调度 |
| `fighter.gd` | 角色状态机、招式推进、判定与受击逻辑 |
| `scripts/battle/` | 战斗子模块：`camera_rig.gd`（镜头）、`combat_theater.gd`（暗屏/拼刀）、`locomotion_controller.gd`（移动）、`pose_resolver.gd`（姿态与缩放）、`vfx_renderer.gd`（特效）、`fighter_ai.gd`（AI）、`combat_sfx_synth.gd`（音效合成） |
| `data/` | 招式表、五形态角色配置、关卡参数、缩放标定与逐帧锚点（`data/landmarks/`） |
| `assets/sprites/enhanced/` | 角色高精像素动作图集（`256×256`）与巨型技能特效图集（`512×512`） |
| `shaders/` | 像素发光（`bvn_vfx_glow.gdshader`）与超必杀暗屏斜切着色器 |
| `tools/` | 确定性标准对局校验（`qa-golden-match.gd`）、动态动作体检（`qa-locomotion.gd`）与自动化门禁工具 |
| `docs/` | 数值平衡表及《外部角色接入 SDK 标准手册》 |

---

## 工程化与质量门禁

- **确定性回归**：通过 `tools/qa-golden-match.gd` 驱动 6 组固定输入标准对局（4,800 ticks），逐帧比对状态 SHA-256 哈希，确保任何显示层优化不会破坏格斗手感与判定。
- **动态动作测量**：通过 `tools/qa-locomotion.gd` + `tools/metrics-report.py` 量化检测身高一致性、动作切换跳变、跑步根点抖动与镜头稳定性。
- **当前开发路线（Stage 6）**：正在持续推进角色缩放统一、大步幅真像素跑步循环、镜头死区/像素对齐优化，以及 `arena.gd` 模块化拆分与 16:9 高清界面升级。

---

## 许可与声明

- **代码与自研数据**：遵循 `LICENSE-BVN.txt`（**GPL-3.0**）开源。
- **同人及素材声明**：本作基于小说《蛊真人》世界观进行非商业同人二次创作，部分致敬参考与美术/音频素材版权归各自原作者所有，仅供学习交流与非商业展示，严禁用于任何商业用途。
