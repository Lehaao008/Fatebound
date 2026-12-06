# 王庭之役 · Stage 4B

用 Godot 4.7.2 打开 `project.godot`。Windows 版将「王庭之役.exe」和同目录的「王庭之役.pck」一同解压后启动。默认 **J / 小键盘 1** 为 P1 / P2 普攻，按键可在设置中修改。

## 训练

- F2 单步，F3 循环当前训练侧形态，F4 重置，F5 切换四跳或六跳，F6 设气，F7 切换陪练，F8 展开面板，F9 显示判定。
- F10 循环自由、近、中、远镜头。三档固定镜头倍率分别为 1.00、0.88、0.72，关闭顿帧的镜头震动和脉冲。
- F11 循环初距，F12 切换训练侧。暂停出招表和训练面板共用同一组五段显示名。

## 增量导入 E 素材

`data/config/stage4b-assets.json` 保留了原包 `设计/E-assets.json` 的 54 项设计。按原文件名把素材放到同一输入目录或 ZIP 中。素材可逐项导入，运行时优先加载到齐的 E 图。

~~~powershell
python tools/import-pixel-pack.py <E素材目录> --stage4b
python tools/import-pixel-pack.py <E素材目录> --check-stage4b
~~~

每格原图是 256×256 RGBA，按行从左到右读取。J 段图为 5×2，其余为 4×2。导入器以 nearest 采样生成运行图集，并检验格数、透明度、重复动作格和已安装素材的 SHA-256。重复导入相同图像会保留既有标点，对应的新图需要重新标点。

用与图集同名的 `-anchors.json` 保存原始格内坐标。按格依次列出对象。人体每格标 `foot`、`brow`、`chin`、`shoulder_front`、`shoulder_back`、`hip`、`palm`、`temple_left`、`temple_right`，龙形可另标不含角的 `crown`。特效每格标 `origin`、`direction`、`target`、`ground`，`direction` 是从起点朝前的第二个坐标。坐标格式为 `[x,y]`，例如 `"foot": [128,216]`。图集可以先装，已安装图集也可单独补标点。`--check-stage4b` 返回 0 代表图和标点齐备，2 代表尚有缺项，3 代表格式或完整性错误。

## 构建和复测

~~~powershell
./build.ps1 -Godot <Godot-console.exe> -Template <windows_release_x86_64.exe> -Output <构建目录> -RequireStage3CArt -RequireStage4Art -Stage3CMaxMiB 40
~~~

正式 E 图齐备时添加 `-RequireStage4BArt -Stage4BPython <python.exe>`。构建日志同时记录 22 MiB 历史门槛与 40 MiB 本批门槛。E 缺项时可构建 A–D 开发版。E 素材在首次开战前装载，同一图集的切格共享纹理。

~~~powershell
godot --main-pack <候选PCK> -- --stage4b-captures=<抓取目录>
godot --main-pack <候选PCK> -- --stage4-effects=<特效目录>
godot --main-pack <候选PCK> --write-movie <录像.avi> --fixed-fps 60 -- --stage4b-movie=0,0,1,1
python tools/qa-stage4b-metrics.py <含effects的基线目录> <含captures和effects的候选目录> <检测输出目录>
~~~

录像参数依次为舞台 0/1、判定框 0/1、镜头 0–3、每个显示步重复 1/2 次。指标脚本使用 Pillow 和 NumPy。新回放规则版本为 7，已标定的掌心发射点与锤击落点按统一世界尺度定位。规则版本 5 和 6 用其原版出生点计算。
