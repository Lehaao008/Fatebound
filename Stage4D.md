# 宿命决战 · 王庭之役　Stage 4D

用 Godot 4.7.2 打开 `project.godot`，按 F5 启动。Stage 4D 对局使用规则 v9，工程也保留 v5–v8 回放入口。旧回放的物理与投射锚点仍由对应规则计算。

## 玩法与数值

- 角色按图集的站姿全轮廓定标，计入头发和龙角。图集内所有动作格共用一次定标结果，足点与技能挂点沿用逐格注册。常规对战的近距缩放目标为 0.94，仅随双方水平间距缓动。
- 普攻读取招式硬直和取消名单，支持 6 帧预输入。若取消窗口起点早于首个攻击判定，主动取消会等该帧结算。方源前四段普攻各最多前移 2.2 世界像素，第五段最多前移 3.2。
- L 用五帧完成 310 地面或 270 空中世界像素的滑行，动作总长六帧，第四帧起可取消。S+L 在 340 世界像素内可穿到对手身后。K 保留起跳惯性，支持空中方向微调与 S+K 快落，普通落地和空中攻击落地均为零僵直。
- 龙公三气归来持续 480 个模拟帧，输出乘 1.28，承伤乘 0.70。方源复活获得最大生命值的 50%，二阶段输出乘 1.30，承伤乘 1.25。

## 素材与并行插槽

第 57–58 号 U 远程特效使用 2048×256 PNG（8×1 格）。第 59–67 号人物扩展图按 1024×512 PNG（4×2 格）接入。两类图的原始单格均为 256×256。使用装有 Pillow 的 Python 导入。

```powershell
python tools/import-pixel-pack.py <E素材目录> --stage4d
python tools/calibrate-fighter-scale.py
python tools/calibrate-fighter-scale.py --check
```

剑浪三叠的三个 `hit_frame` 分别发出 `stage` 为 0、1、2 的剑浪。可选 `draw_custom_shot(arena, shot, helpers) -> bool` 返回 `true` 时接管弹幕绘制。委托的 `projection_scale` 为可调用值。五形态的 U 弹幕保留自己的 `move_id`，通过 `u_atlas` 指向方源或龙公特效图集。缺图时使用工程随附的旧图或内置绘制。

## 验证命令

```powershell
godot --headless --path . -- --self-test
godot --headless --path . --script tools/qa-stage4b-replay.gd -- record-540 stage4d-540-replay.json 9
godot --headless --path . --script tools/qa-stage4b-replay.gd -- replay stage4d-540-replay.json 9
```
