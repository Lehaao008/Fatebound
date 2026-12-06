# Stage 4C 主引擎与骨骼标定

用 Godot 4.7.2 打开 `project.godot`。Windows 发行包解压后运行同目录的 `王庭之役.exe`，并保留 `王庭之役.pck`。

## 骨骼比例和素材

方源两形态采用 94 个世界单位，龙公三形态从脚底量到不含角的颅顶，采用 98 个世界单位。常用 0.92 倍镜头下，720p 的投影约为 131.8 和 137.4 像素。Godot 的渲染和挂点投影共用逐格尺寸系数。

标定优先采用 E 图显式头脚坐标。方源本批 E 图提供太阳穴和眉线，脚底沿用标点，头顶由太阳穴范围内的头发像素读取。历史图使用随包已有标点、人工补标以及头发像素估算，坐标来源保存在标定数据中。

```powershell
python tools/import-pixel-pack.py <E素材目录> --stage4b
python tools/calibrate-fighter-scale.py
python tools/calibrate-fighter-scale.py --check
godot --headless --path . -- --self-test
```

新增 E-fx-melee 和 E-fx-aftermath 均为八格单行 2048×256 PNG。导入器逐格核验有效透明区域，并在缺省时从有效像素生成标点。素材为可选增量，原 E 图 54 项的验收计数独立。

## 插槽

启动时探测并实例化以下 `RefCounted` 脚本，读取可选 JSON。把协作者文件放入对应路径后重新运行工程即可加载。

| 路径 | 方法与数据 |
| --- | --- |
| `scripts/battle/hit_feedback.gd` | `setup(config)` 接收 `data/config/hit-feel.json`；`compute_hit_response(tier, is_guard, is_parry, combo_peak)` 返回 `freeze_ticks`、`shake`、`flash_ticks`、`flash_alpha`、`tint_frames`、`slow_frames`、`hit_shake_target`。最后一项是受击者水平抖动的像素振幅。 |
| `scripts/battle/vfx_renderer.gd` | `reset()`、`on_cast_start(payload)`、`on_hit_confirm(payload)`、`step(tick)`、`draw_back(canvas, helpers)`、`draw_front(canvas, helpers)`。起手事件包含招式、施法方形态、世界挂点和目标坐标，命中事件包含接触点、伤害、防御、弹反与 KO 标记。绘制辅助字典含 `project(x, y)`、`projection_scale()`、`ground`、`viewport`、`draw_pixel_frame` 和可选 E 特效绘制接口。 |
| `scripts/battle/fighter_ai.gd` | `reset()`、`decide(state)`。状态包含 `tick`、`rng_roll`、`difficulty`、`self`、`enemy`、`active_shots`、`stage_bounds`。字典和嵌套集合只读。返回 `hold`、`pressed`、`debug_action`。 |
| `data/config/frame-balance-patch.json` | `moves_patch`、`profiles_patch`、`combat_constants` 深层合并。招式可用 `fy.j1` 等招式 ID，或按角色组和招式槽位索引。补丁里的帧字段以 60 Hz 运行步计。 |

内置打击反馈保底为 3、5、7、9 帧。旧回放保留原规则与投射锚点。Stage 4C 新录制使用规则 v8。
