# 《宿命决战·王庭之战（fate-v5）》外部角色接入 SDK 标准手册

本手册面向外部角色与形态设计人员。依托项目的数据驱动 Character SDK 架构，新增完整可玩角色或二阶段觉醒形态**只需新增/追加 JSON 配置与 E 系列透明通道 PNG 图集**，全程**严禁且无需修改 `arena.gd`、`fighter.gd` 或 `scripts/battle/fighter_ai.gd` 的任何代码**。

---

## 一、零改代码接入文件清单

假设你要接入一名新角色（例如凤九歌，基础形态 ID 为 `fjg`，二阶段形态 ID 为 `fjg2`），仅涉及以下数据与美术资产文件：

| 序号 | 文件路径 | 作用说明 |
| :---: | :--- | :--- |
| 1 | `data/config/packs.json` 与 `data/config/select.json` | 注册可选角色主 ID（如 `"fjg"`），使选人界面与资源装载管线自动识别 |
| 2 | `data/moves.json` | 在 `heroes` 数组末尾追加该角色的 20 个标准招式基础模板（记住新增项的数组下标 `hero`，如 `2`） |
| 3 | `data/config/combat-profiles.json` | 定义每个形态（`fjg`、`fjg2`）的帧数据、判定距离、伤害、耗气与 2 条专属派生路线 |
| 4 | `data/config/fighter-scale.json` | 定义各形态的世界站立高度、`stage4b` 源像素转世界缩放比与 7 个解剖学基准锚点 |
| 5 | `data/config/stage4b-assets.json` 与 `stage4b-animation.json` | 注册每形态必备的 10 张 E 系列图集元数据（待机 1 张 + 五段普攻 5 张 + 段间过渡 4 张）及可选 `fx` 特效图集 |
| 6 | E 系列透明 PNG 与 `-anchors.json` | 交付单格 `256×256`、8-bit RGBA 透明底 PNG 图集与骨骼/特效标点 JSON，通过导入脚本生成运行态纹理 |

> **命名约束**：`profile_id` 必须由小写字母开头，仅含小写字母、数字或下划线（正则 `^[a-z][a-z0-9_]*$`），同一角色的进阶形态建议沿用 `<base>2`、`<base>3` 命名（如 `fy` → `fy2`，`lg` → `lg2` → `lg3`）。

---

## 二、分步配置规范

### Step 1：注册角色与基础招式槽位（`packs.json` / `select.json` / `moves.json`）

1. 在 `data/config/packs.json` 的 `"fighters"` 数组追加主形态 ID（如 `"fjg"`），并在 `data/config/select.json` 的 `"char_list"` 中追加 `{"id": "fjg"}`。
2. 在 `data/moves.json` 的 `"heroes"` 数组末尾追加一个角色招式字典（假设其下标为 `2`）。该字典**必须完整包含以下 20 个标准战斗槽位**（另建议保留 `"万解"`、`"瞬步"`、`"防御"`、`"被动"` 4 个系统槽位）：

| 类别 | 必填槽位键名（共 20 个） | 默认按键映射 |
| :--- | :--- | :--- |
| 五段普攻 | `砍1`、`砍2`、`砍3`、`砍4`、`砍5` | 地面连续 `J` |
| 方向特殊技 | `砍技1`（下前 `J`）、`砍技2`（上挑 `↑J`）、`背身`（`↓J`） | 地面方向 + `J` |
| 仙道杀招 | `招1`（`U`）、`招2`（当身/反制 `↓U`）、`招3`（突进/防空 `↑U`） | 地面 `U` 系 |
| 必杀与超必 | `必杀`（`I`，100 气）、`上必杀`（`↑I`，120 气）、`超必杀`（`↓I`，300 气） | 地面 `I` 系 |
| 空中招式 | `跳砍`（空中 `J`）、`跳招`（空中 `U`）、`空中必杀`（空中 `I`） | `y < 0` 浮空态 |
| 破防与派生 | `摔1`（近身无视防御投技 `L+J`）、`派生3`（路线 0 终结）、`派生4`（路线 1 终结） | 组合键 / 路线触发 |

每个基础槽位对象中，`"slot"` 字段必须与键名完全一致，并声明非负 `"damage"`、`"qi"`（`0..300`）、`"frames"`、`"hit_frames"` 与 `"cancel_window"`。

---

### Step 2：配置形态帧表与双派生链（`data/config/combat-profiles.json`）

在 `data/config/combat-profiles.json` 中为新形态添加顶层键值，核心规则如下：

1. **绑定基础角色下标**：外部角色必须显式填写整数 `"hero": <index>`（对应 `data/moves.json` 中 `heroes[<index>]` 的位置）。
2. **`move_id` 唯一前缀硬约束**：`moves` 内全部 20 个必填槽位都必须声明非空 `"name"` 与 `"move_id"`，且 `"move_id"` **必须以 `"<profile_id>."` 开头**（例如 `"fjg.j1"`、`"fjg.si"`），全表唯一不重复。
3. **纯数据驱动动作模式（`"style": "profile_action"`）**：
   - **五段普攻（`砍1`~`砍5`）**：必须提供正整数 `frames`、升序命中帧 `hit_frames`（`1 <= hit_frame <= frames`）、正数 `reach`、`cancel_window: [start, end]` 与命中加速取消窗 `hit_cancel_window: [start, end]`。
   - **技能/必杀/投技/派生（除 `招2` 当身槽外）**：统一使用 `"style": "profile_action"`，无需编写代码即可由状态机按帧结算，必填正整数 `frames`、`startup >= 1`、`active >= 1`、`recovery >= 0`、非空 `hit_frames` 与正数 `reach`。
4. **双派生路线（`routes`）硬约束**：
   - `routes` 数组长度**必须恰好为 `2`**（`fighter.gd` 自动将 `routes[0]` 尾段映射为 `"派生3"`，将 `routes[1]` 尾段映射为 `"派生4"`）。
   - 每条路线长度 `>= 2`，节点仅允许填写本形态 `moves` 中已存在的槽位名或跳跃取消符 `"K"`。

```json
{
  "fjg": {
    "title": "魔音镇魂·凤九歌",
    "hero": 2,
    "moves": {
      "砍1": {
        "name": "宫音指",
        "move_id": "fjg.j1",
        "frames": 22,
        "hit_frames": [7],
        "cancel_window": [12, 19],
        "hit_cancel_window": [9, 15],
        "reach": 118,
        "normal_top": -98,
        "normal_height": 62,
        "damage": 38,
        "step": 5
      },
      "招2": {
        "name": "俯仰天地壁",
        "move_id": "fjg.su",
        "active": 10,
        "route_link": true
      },
      "必杀": {
        "name": "一曲大风歌",
        "move_id": "fjg.i",
        "style": "profile_action",
        "behavior": "rock_fan",
        "frames": 60,
        "startup": 16,
        "active": 16,
        "recovery": 28,
        "hit_frames": [16, 28],
        "damage": 68,
        "qi": 100,
        "hitType": 2,
        "reach": 165,
        "step": 0,
        "cancel_window": []
      }
    },
    "routes": [
      ["砍2", "背身", "招1"],
      ["砍技2", "K", "跳招", "空中必杀"]
    ]
  }
}
```
*(注：上例仅展示关键槽位写法，实际交付时 `moves` 须填齐全部 20 个标准槽位。)*

---

### Step 3：配置体型缩放与解剖学基准点（`data/config/fighter-scale.json`）

在 `data/config/fighter-scale.json` 的 `"profiles"` 下新增同名 `profile_id` 条目：

- **`world_standing_height`**：角色世界空间标准站高（常规人形 `96`，魁梧体型 `104~108`）。
- **`source_to_world.stage4b`**：E 系列 `256×256` 原图中脚底基准线为 `y = 216`、标准头顶约为 `y = 40`（立高 `176px`，导入运行态 `128×128` 折半后为 `88px`），因此标准归一化系数固定为 `1 / 88 = 0.011363636363636364`。同一角色不同形态间的 `stage4b` 系数偏差不得超过 `20%`。
- **`baseline_landmarks`**：必须提供 `foot`、`brow`、`chin`、`shoulder_back`、`shoulder_front`、`hip`、`palm` 共 **7 个基准点**（`0..256` 坐标），且纵向高度严格满足人体拓扑顺序：`brow[1] < chin[1] < hip[1] < foot[1]`。

```json
"fjg": {
  "world_standing_height": 98,
  "reference": ["stage4b/E-fjg-idle", 0],
  "source_to_world": {
    "legacy": 0.010416666666666666,
    "stage4b": 0.011363636363636364
  },
  "legacy_root": [64, 105],
  "dragon_horn_top": null,
  "baseline_landmarks": {
    "foot": [64, 105],
    "brow": [66, 22],
    "chin": [66, 37],
    "shoulder_back": [58, 39],
    "shoulder_front": [74, 41],
    "hip": [62, 65],
    "palm": [80, 52]
  }
}
```

---

### Step 4：准备 E 系列透明 PNG 图集与资产注册（`stage4b-assets.json`）

#### 1. 图集美术硬规格
- **文件编码**：**8-bit RGBA 透明背景 PNG**（严禁残留棋盘格、黑底/绿幕杂边或 JPEG 转存伪影；单格尺寸固定 `256×256` 像素，按行从左到右排列）。
- **基准对齐**：人物默认面朝右（`face = +1`），站立脚底落点统一对齐单格 `foot = [128, 216]`，标准头顶约 `y = 40`（发冠/龙角可自然超出，但禁止跨格缩放脸部比例）。
- **每形态必备 10 张动作图集清单**：

| 资产 ID | 文件名 | 类型 (`kind`) | 网格 (`layout`) | 原图总像素尺寸 | 关键帧要求 |
| :--- | :--- | :---: | :---: | :---: | :--- |
| `E-<id>-idle` | `E-<id>-idle.png` | `idle` | `4x2`（8 格） | `1024 × 512` | 第 0 格为定标基准帧，8 格呼吸微循环 |
| `E-<id>-j1` ~ `E-<id>-j5` | `E-<id>-j1.png` ~ `j5.png` | `strike` | `5x2`（10 格） | `1280 × 512` | `0..5` 蓄势推进，**第 `6` 格为命中接触极姿**，`7..9` 制动回收 |
| `E-<id>-link12` / `23` / `34` / `45` | `E-<id>-link12.png` 等 4 张 | `link` | `4x2`（8 格） | `1024 × 512` | 相邻两段普攻之间的 8 格独立肢体衔接过渡 |
| `E-fx-<name>` *(可选)* | `E-fx-<name>.png` | `fx` | `4x2`（8 格） | `1024 × 512` | 专属刀光/音刃/气柱独立透明特效层 |

#### 2. 注册 JSON 与骨骼标点
1. 在 `data/config/stage4b-assets.json` 中追加上述 10 项（及可选 `fx` 项），确保 `"file"` 严格等于 `"<id>.png"`，`"cell"` 为 `[256, 256]`，且若填写 `"prior"`（如 `"E-fjg-idle.png"`），目标文件必须已在同表注册。
2. 若项目启用了 `data/config/stage4b-animation.json`，同步在 `"profiles"` 下添加 `fjg` 的 `idle`、`strikes`（`砍1..砍5`，`contact_cell: 6`，`source_root: [128, 216]`）与 `links`（`砍2..砍5`）映射。
3. 为每张图集配套同名 `<id>-anchors.json`（长度等于总格数 `8` 或 `10`）：
   - **角色图集每格必填 9 键**：`foot`、`brow`、`chin`、`shoulder_front`、`shoulder_back`、`hip`、`palm`、`temple_left`、`temple_right`（有角角色可加标 `crown`）。
   - **特效图集每格必填 4 键**：`origin`、`direction`、`target`、`ground`。
4. 使用官方像素包导入器安装 E 系列图集：
   ```powershell
   python tools/import-pixel-pack.py <E素材目录> --stage4b
   python tools/import-pixel-pack.py <E素材目录> --check-stage4b
   ```

---

## 三、SDK 自动化验收命令与排错指南

提交角色包前，**必须运行零依赖质检脚本 `tools/validate-character-sdk.py` 并确保退出码为 `0`**：

```powershell
# 1. 全量校验仓库内所有角色与形态配置（必填字段、招式引用、缩放一致性、无缺失资产引用）
python tools/validate-character-sdk.py

# 2. 仅针对新接入的单个形态（如 fjg）快速定向质检
python tools/validate-character-sdk.py --profile fjg

# 3. 连同本地未打包的 E 系列透明 PNG 原图与 -anchors.json 目录一起做严格像素级校验
python tools/validate-character-sdk.py --profile fjg --assets-dir ./my_character_e_sheets --require-png

# 4. 在 CI / 自动化流水线中输出机器可读的 JSON 质检报告
python tools/validate-character-sdk.py --json
```

### 退出码与常见报错速查

- **退出码 `0`**：显示 `[PASS]`，所有配置字段、跨表引用、缩放拓扑与 E 系列图集规格全部合规，可直接进游戏对战与 AI 立回实测。
- **退出码 `1`**：质检未通过，标准错误流（`stderr`）会逐条列出具体文件、形态槽位与修复提示：
  - `move_id 必须以 <id>. 为前缀` → 检查 `combat-profiles.json` 中是否误复制了其他角色的 `move_id`（如残留 `fy2.j1`）。
  - `routes 必须为长度恰好为 2 的二维数组` → 补齐 2 条派生链，且确认链中每个节点名均存在于 `moves` 或为 `"K"`。
  - `基准点纵向拓扑倒置` → 检查 `fighter-scale.json` 的 `baseline_landmarks` 是否填反了 `[x, y]` 顺序（需满足 `brow.y < chin.y < hip.y < foot.y`）。
  - `缺失形态必需的 E 系列资产定义` / `必须为 8-bit RGBA 透明通道 PNG` → 核对 10 张 `E-<id>-*` 图集命名、网格（`strike` 为 `5x2`，其余为 `4x2`）并重新导出带 Alpha 通道的 32 位色深 PNG。
