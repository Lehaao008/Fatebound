<div align="center">

<img src="art/poster.png" alt="Fatebound 宿命决战" width="760" />

# 宿命决战 · 王庭之役（Fatebound）

**基于《蛊真人》世界观的 2D 像素横版格斗同人作品 · Godot 4 引擎打造**

*「早岁已知世事艰，仍许飞鸿荡云间。」*

![Version](https://img.shields.io/badge/Release-Alpha0.1%20(0.1.0--alpha)-D8A94B?style=flat)
![Engine](https://img.shields.io/badge/Godot-4.7.2%20(gl__compatibility)-478cbf?logo=godot-engine&logoColor=white)
![Simulation](https://img.shields.io/badge/Simulation-60Hz%20Fixed%20Frame-crimson)
![License](https://img.shields.io/badge/Code%20License-GPL--3.0-blue)

</div>

---

## 版本状态：`Fatebound Alpha0.1`（`v0.1.0-alpha`）

`Fatebound Alpha0.1` 是项目完成 **Stage 9 全面战斗与视觉大修** 后的首个公开试玩预发布版本（Windows x64），聚焦于 60Hz 固定帧确定性格斗手感、像素仙侠双字体与暗金玄玉 UI 重铸、`S`/`↓` 真格挡与破防体系、60fps 全形态普攻刀罡与流体「剑浪三叠」、五通道重打击感与低频拳肉/金铁音效、龙公三阶觉醒射程/伤害阶梯与爽快回气经济，以及通用数据驱动角色扩展引擎（`FighterManifest`）。

> 详细更新日志与 Release 校验信息请参阅：[CHANGELOG.md](CHANGELOG.md) 与 [Fatebound Alpha0.1 发布说明](docs/releases/Fatebound-Alpha0.1.md)。

---

## 核心特性

### 1. 双雄五形态、三阶觉醒与爽快回气经济
- **古月方源（`fy` 玄袍本尊 → `fy2` 春秋蝉）**：魔道逆流攒水与春秋蝉复生反杀；涵盖月刃血弧、定仙游、万我第一式·大手印、逆流河水弹反，以及二阶段五指拳心剑、四层流体「剑浪三叠」、魂印斩。
- **天庭龙公（`lg` 紫鬃龙威 → `lg2` 龙御上宾 → `lg3` 三气归来）**：霸体压制与三气决死；二阶与三阶普攻射程呈 **`1.0x → 1.26x → 1.48x`**、伤害呈 **`1.0x → 1.18x → 1.42x`** 阶梯跃升，涵盖撼世龙锤、龙啸波、气盖山河、龙门崩界与白金雷霆终焉技。
- **爽快回气经济**：开局自带 **50 气**、完整六连普攻回气 **`117.7`**，配合格挡、拼刀（`+24` 气）与弹反（`+32` 气）形成高节奏杀招博弈循环。
- **三名协助角色**：白凝冰（冰封）、黑楼兰（真武）、秦百胜（拳心剑）。
- **双宽幅像素舞台**：**王庭福地 · 真阳楼** 与 **天庭 · 宿命战场**（均支持宽幅无缝卷轴与 1:1 地面像素锁定，另含随机战场）。

### 2. 硬核 60Hz 确定性格斗内核、`S` 键真格挡与五通道重打击感
- **`S` / `↓` 真格挡与破防体系**：按住下方向键触发正统防线，面对近战必杀、300 气超必杀与「剑浪三叠」等飞行道具均实现 **零穿透、零掉血**，同步绽放玄玉金罡护盾受击碎晶特效；配合 **`180` 点护体格挡值**、十晶格破防槽与 **`42t` 破防硬直**机制形成真实压制博弈。
- **60fps 刀罡特效与流体「剑浪三叠」**：全形态普攻解封双层 `BLEND_MODE_ADD` 刀罡轨迹，重铸四层流体拖尾「剑浪三叠」与 60fps 亚像素位移插值，动作与波浪衔接丝滑锐利。
- **五通道重打击感与厚重低频音效**：非对称顿帧（攻守分离 Hitstop）、地震级竖向震屏与镜头脉冲踢脚（Camera Kick）、受击白闪/金罡着色器 Uniform 联动、高频碎晶粒子与重构后的低频拳肉/金铁合成打击音。
- **固定节拍 6 段普攻连段与暗屏绝杀演武（`BlackBackView`）**：预输入缓冲与固定出招节拍解耦；100 气超必杀战术定格与 300 气终极大招全屏斜切 + 专属特写立绘横幅，搭配 `512×512` 像素巨型特效。
- **黄金确定性锁（Golden Determinism Lock）**：12 组标准对局（G1–G12）逐帧 SHA-256 链式校验 + 3×12 极端镜头与展示层扰动隔离验证，确保画面/UI 改动零污染战斗模拟。

### 3. 像素仙侠双字体、整像素暗金玄玉 UI 与四标签设置中心
- **开源双字体与整像素石刻重铸**：内嵌 **`Fusion Pixel 12px`**（关闭抗锯齿与亚像素定位，800×600 与 1600×1200 下刀锋锐利）与 **`MaShanZheng`** 仙侠书法字体；全面重铸为 2px 整像素阶梯切角、烘焙暗金回纹角花、古铜铆钉、朱砂篆印与 7px 十晶格护体格挡槽（覆盖标题页、选人页、战斗 HUD、暂停招式表、结算页与演武抽屉）。
- **四标签设置中心**（`SettingsStore` 双文件 Schema v8 持久化 + 坏档自动备份自愈）：
  1. `01 操控与手柄`：1P/2P 10 槽位键盘 + 手柄按键/摇杆轴双设备改键、0.35 摇杆死区、跨玩家冲突告警、同玩家键位互换、多步 Undo 撤销栈与一键恢复默认。
  2. `02 画面与窗口`：4 档分辨率预设（`800×600` / `1280×960` / `1600×1200` / `1920×1080`）、窗口化 / 无边框全屏 / 独占全屏、2× 整数像素锐利缩放、VSync 与场景动态粒子开关，全局支持 `Alt+Enter` 秒切全屏。
  3. `03 音律混音`：Master / BGM / SFX / Voice 四轨独立调节、实时节流试听与一键静音。
  4. `04 对局与演武`：回合血量/时长/胜局、6 档 AI 难度及演武场规则配置。

### 4. 演武训练场（Training Arena）
- 可折叠演武工具抽屉（`F8`）：即时满血满气、5+1 档假人行为（静止 / 防御 / 低波 / 反击 / 自动防御 / 实战 AI）、判定框与攻防帧差徽标（`+F / 0F / -F`）、四档一键重摆距离（92 贴身 / 160 中距 / 320 远距 / 650 全屏）、单帧步进（`F2` + `.`）与五形态实时热切（`F3`）。

### 5. 通用数据驱动角色引擎（`FighterManifest`）
- 角色形态链、普攻段数与射程倍率、专属量表、反制处理器、阶段切换与 AI 战术均由 `data/fighters/<id>/manifest.json` 与无状态处理器完全驱动（彻底清零硬编码角色 ID 回退表），支持**零修改核心战斗代码**接入全新第三角色原型（已通过 `tools/qa-stage8-manifest-extensibility.gd` 自动化实证）。

---

## 操作键位与手柄说明

默认键位可在游戏内 **「天工设置改键」** 自由自定义（支持键盘与 XInput/标准手柄同时使用）：

| 动作 | 1P 键盘（左区） | 2P 键盘（小键盘） | 手柄默认（1P=设备0 / 2P=设备1） |
| --- | :---: | :---: | :---: |
| 移动 / 蹲防 | `W` `A` `S` `D` | `↑` `←` `↓` `→` | 左摇杆（死区 `0.35`） |
| 普攻（6 段连击 / 方向派生） | `J` | `Num1` | `X` |
| 跳跃 / 二段跳 | `K` | `Num2` | `A` |
| 瞬步（突进 / `↓+瞬步` 绕背 / 受击替身） | `L` | `Num3` | `B` |
| 远程 / 弹反（`U` / `↓+U` / `↑+U`） | `U` | `Num4` | `Y` |
| 必杀 / 超必杀（`I` / `↑+I` / `↓+I`） | `I` | `Num5` | `RB` |
| 召唤助攻 | `O` | `Num6` | `LB` |

### 系统与演武场快捷键
- **全局热键**：`Esc` 暂停 / 返回 · `Alt+Enter`（及非训练模式下的 `F11`）切换全屏 / 窗口 · `Q` / `E` 在设置与暂停界面切换标签页
- **演武场热键**：`F2` 开关单帧步进（开启后按 `.` 逐帧推进）· `F3` 切换五形态 · `F4` 重置对局 · `F5` 空中跳跃次数 · `F6` 气量预设 · `F7` 假人 5+1 档行为 · `F8` 展开/收起演武面板 · `F9` 判定框开关 · `F10` 镜头预设 · `F11` 四档距离重摆 · `F12` 切换 1P/2P 操控侧

---

## 下载与运行（`Fatebound Alpha0.1`）

### 方式一：直接下载 GitHub Release（Windows x64 推荐）
1. 前往本仓库 [Releases](https://github.com/Lehaao008/Fatebound/releases) 页面，下载 **`Fatebound Alpha0.1`**（标签 `v0.1.0-alpha`）附件中的 **`Fatebound-Alpha0.1-win64.zip`**（可选同时下载 `SHA256SUMS.txt` 校验文件完整性）。
2. **完整解压**压缩包到本地任意目录（请勿在压缩软件预览窗口内直接双击运行）。
3. 确认解压目录内同时存在主文件名一致的 **`Fatebound.exe`** 与 **`Fatebound.pck`**，双击 **`Fatebound.exe`** 即可启动游戏。
4. 配置文件默认保存在 `%APPDATA%\FateCourtDuel\`（`settings.cfg` 与 `keys.cfg`）。

### 方式二：从源码运行与本地打包
环境要求：**Godot 4.7.2**（`gl_compatibility` 渲染后端）及同版本 Windows x86_64 Release 导出模板、Python 3（用于自动化校验与打包）。

```powershell
# 1. 设置本机 Godot 4.7.2 与导出模板路径
$env:GODOT = "D:/path/to/Godot_v4.7.2-stable_win64_console.exe"
$env:GODOT_TEMPLATE = "D:/path/to/windows_release_x86_64.exe"

# 2. 直接从源码启动游戏
& $env:GODOT --path .

# 3. 使用标准发版脚本生成 dist/Fatebound-Alpha0.1/ 可分发压缩包与 SHA256SUMS.txt
powershell -ExecutionPolicy Bypass -File ./tools/package_release.ps1

# （兼容旧工作流：也可使用 ./build.ps1 执行传统导出与发行包回归）
```

---

## 工程目录与架构

| 路径 | 说明 |
| --- | --- |
| `main.tscn` / `arena.gd` | 主场景与核心 60Hz 对局循环、资源装载与输入调度 |
| `fighter.gd` | 通用角色状态机、招式推进、判定与受击逻辑 |
| `scripts/fighter_manifest/` | `FighterManifest` / `FighterRegistry` 及无状态阶段、反制、AI 处理器 |
| `scripts/settings/` | `SettingsStore`（Schema v8）、`DisplayController`、`AudioSettings`、`InputBindings`、`TrainingSettings` |
| `scripts/ui/` | 「暗金玄玉」模块化 UI 视图层（`title_view` / `select_view` / `hud_view` / `settings_modal` / `training_drawer` / `pause_movelist_view` / `result_view`） |
| `scripts/battle/` | 战斗子模块：`camera_rig`、`combat_theater`、`locomotion_controller`、`pose_resolver`、`vfx_renderer`、`fighter_ai`、`combat_sfx_synth` |
| `data/` | 角色 `FighterManifest`（`data/fighters/`）、招式表、关卡参数、缩放标定与逐帧锚点（`data/landmarks/`） |
| `assets/fonts/` | 开源像素/书法双字体（`Fusion Pixel 12px` 与 `MaShanZheng`）及 OFL 许可 |
| `assets/sprites/enhanced/` | 角色高精像素动作图集（`256×256`）与巨型技能特效图集（`512×512`） |
| `shaders/` | 角色受击/气场（`bvn_fighter_aura.gdshader`）、像素发光（`bvn_vfx_glow.gdshader`）与暗金玄玉 UI 着色器 |
| `tools/` | 发版打包脚本（`package_release.ps1`）、黄金确定性审计（`audit-stage8-golden.py`）、设置/扩展性/反偷工门禁套件 |
| `docs/` | Release Notes（`docs/releases/`）、数值帧表及《外部角色接入 SDK 标准手册》 |

---

## 质量与零回归门禁

每次发版均需通过全套自动化验收门禁：
- **Stage 9 七大痛点反敷衍全量硬门禁**：`godot --headless --path . --script tools/qa-stage9-overhaul.gd -- --strict-all`（覆盖双字体加载、`S` 键零穿透零掉血真格挡与破防、龙公二/三阶射程伤害阶梯、回气经济、五通道重打击感与低频音效）
- **黄金确定性锁**：`python tools/audit-stage8-golden.py`（12/12 标准对局逐帧 SHA-256 零漂移 + 3×12 极端镜头扰动隔离 `CAMERA_ISOLATION_PASS`）
- **设置子系统单元测试**：`godot --headless --path . --script tools/qa-stage8-settings.gd`（195 项断言覆盖双文件持久化、默认 `1P = J (74)` 防污染校验、坏档自愈、边界裁剪、双设备改键、四轨混音与训练场模型）
- **通用角色引擎扩展性实证**：`godot --headless --path . --script tools/qa-stage8-manifest-extensibility.gd`（零改核心代码加载第三原型角色完整验证）
- **反偷工与美术/帧表总检**：`python tools/audit-stage5d-anti-slop.py --require-pck`（15/15 门禁 0 告警）
- **Stage 4 / Stage 5C 核心与比例回归**：`tools/qa-stage4.gd`、`tools/qa-stage5c.gd`、`tools/qa-stage5c-scale.gd`

---

## 许可与致谢

- **代码与自研数据**：遵循 [LICENSE-BVN.txt](LICENSE-BVN.txt)（**GPL-3.0**）开源。
- **同人及素材声明**：本作基于小说《蛊真人》世界观进行非商业同人二次创作，致敬经典 BVN（死神 VS 火影）横版像素格斗手感。部分致敬参考与美术/音频素材版权归各自原作者所有，仅供学习交流与非商业展示，严禁用于任何商业用途。
