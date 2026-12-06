
# 王庭之役 · Stage 3C 开发版

用 Godot 4.7.2 打开此目录下的 project.godot。Windows 开发包里，将「王庭之役.exe」和「王庭之役.pck」保存在同一目录，双击 EXE 即可启动。

## 训练模式

- **F3** 循环选择方源、春秋蝉复生、龙公、龙御上宾、三气归来。**F4** 重置，初距 160 世界单位。
- **F5** 切换总计四跳或六跳。**F6** 循环设置 300、299、120、119 或 0 气。训练初始气量固定，命中可以回气。
- **F7** 切换静止、防御、周期低波及普通攻击。对战设置可开启 **F2** 单步推进。
- 按暂停查看当前形态出招表。龙公常态 WI 需 120 气，SI 需 300 气。两套按键都支持先按方向、释放次序交换及硬直缓冲。

## 导入后续 C 图

在 Godot 项目根目录运行。导入器需要 Python 和 Pillow。<C图目录> 使用成图所在目录的实际路径。

~~~powershell
python tools/import-pixel-pack.py "<C图目录>" --check-stage3c
python tools/import-pixel-pack.py "<C图目录>" --stage3c --anchor-previews "<工程外预览目录>"
~~~

只读检查返回 0 表示齐备，2 表示仍缺成图或锚点，3 表示格式错误。文件名与 data/config/stage3c-animation.json 一致。标点文件名为「图编号-anchors.json」，按清单的 anchor_cells 顺序保存各格原始坐标，例如 [[135,113],[137,116]]。导入生成切片及 SHA-256 清单，并用同一变换生成锚点预览。已标定的白发 SI 使用 B05 掌心与原 A09 飞剑，C 图到达后可以加载独立特效。母版及标点预览放在工程外。

~~~powershell
./build.ps1 -Godot "<Godot console.exe>" -Template "<windows_release_x86_64.exe>" -Output "<构建目录>" -RequireStage3AArt -RequireStage3BArt
~~~

成图齐备时增加 -RequireStage3CArt。默认 PCK 预算为 22 MiB，budget.log 记录原门槛结果。需要为美术齐备的候选提高预算时，通过 -Stage3CMaxMiB 明示新上限。

## 复跑核验

~~~powershell
godot --headless --path . -- --self-test
godot --headless --path . --script res://tools/qa-stage3c-matrix.gd -- "<动作矩阵.tsv>"
godot --headless --path . --script res://tools/qa-stage3c-mobility.gd
~~~

回放使用规则版本 5。新回放写入 last_replay_v5.json，保留原 last_replay.json。运行中的战斗配置及素材锚点会写入兼容校验。读取旧版回放时，界面显示对应规则版本。

