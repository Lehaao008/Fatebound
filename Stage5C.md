# 王庭之役 Stage 5C

## Windows 启动

解压发行包，保持 `王庭之役.exe` 和 `王庭之役.pck` 同目录，双击 EXE。A/D 疾跑，J 普攻，K 跳跃，L 瞬步，U 技能，I 必杀，S+I 超必杀。

## 重建发行版

用 Godot 4.7.2 打开 `project.godot`。使用 Windows x86-64 的同版本发布模板运行以下命令。工具安装路径可用 `-Godot` 和 `-Template` 指定。

```powershell
./build.ps1 -RequireStage5BArt -RequireStage5CArt -MaxPckMiB 150
```

构建会执行发行包自检和 Stage 3C、4、5A、5B、5C 回归。完整发布验证还使用 `tools/qa-stage5c-scale.gd`、`tools/qa-stage5c-hard.gd`、`tools/qa-stage5c-replay.gd` 和 `tools/audit-stage5c-master-polish.py`。参数及原始输出见配套 QA 包。

## 图集与运行规则

- 高清图集共 102 张。Stage 5B 48 张中，10 张旧疾跑和过渡图位于 `assets/sprites/stage5b/`，其余位于 `assets/sprites/enhanced/`。Stage 5C 的 54 张原图覆盖到 `assets/sprites/enhanced/`，逐格标点保存在 `data/landmarks/`，由 `data/config/stage5c-atlases.json` 注册。
- 五形态命中时的 J 六段为 15、15、15、16、16、18 tick。A/D 首帧转向，第 2 tick 达到 12 世界像素/tick。地面、空中和 S+L 的基准位移分别为 480、440、500 px。绕背结束距离为 135 px。
- 100 气必杀与 300 气超必杀分别定格 28、46 tick。拼刀与对波定格 10 tick。王庭、天庭的世界边界均为 0–3200 px。
- 发行回放版本为 12。Stage 5C 读取 7 号补丁与特效时间轴。七个重点招式采用共享接口契约规定的三阶段时长，龙公三阶 SI 为 112 tick、九段命中。
