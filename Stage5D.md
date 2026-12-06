# Stage 5D 主引擎底座

瞬步从触发角色当前的 `actor_pose` 采样纹理、脚点、姿态和缩放。三道残影沿本次实际移动向量排列，起始透明度为 0.55、0.32、0.15，10 tick 内淡出。旧版含人物的瞬步、弹反图集保留在历史槽位中，引擎会识别输入包中的旧图并使用纯特效备用帧。图腾由镜头层在栏杆前景之前绘制，旧版带雾的图腾在素材替换前跳过。

超必杀以 z=90 绘制暗幕和斜切，z=91 绘制一张立绘，z=92 绘制一块居中的书法牌。白发方源立绘缺失时使用方源立绘。龙公二、三形态优先使用本形态专属连段，素材缺失时使用本形态的普通攻击帧。

## 素材合包位置

素材包 1、2 的成品 PNG 覆盖 `assets/sprites/enhanced/`，逐格锚点 JSON 覆盖 `data/landmarks/`。新增八张龙公专属连段和白发方源特写已登记，使用同名 PNG 与锚点文件。骨架位置标注沿用 `head_top` 和 `foot_anchor`。

## 运行验收

门禁脚本沿用 Stage 5C 的 12 项规则，使用 Pillow 读取新增门禁的 RGBA 像素。导入 Godot 项目后，可以执行下列命令。

```text
python tools/audit-stage5d-anti-slop.py --godot <Godot> --runtime-log <Stage5C回归日志> --scale-log <姿态尺度日志> --stress-report <Hard对战与逐帧回放报告> --pck <导出的PCK> --require-pck --json
```

Gate 13 逐格测量 40 张角色动作图集的头宽／身高，检查龙公头部的紫鬃像素。Gate 14 会拒绝已知含人物的原版特效，检查每个图腾单元的透明边框。新瞬步和新弹反图的内容由逐格目检确认，目检记录通过 PNG 的 SHA-256 绑定到受检文件。默认读取 `data/landmarks/stage5d-vfx-review.json`，也可用 `--vfx-review` 指定记录。

合包后的 Gate 13 在 26 张图集中使用 `tools/stage5d-head-review.json` 标注逐格头骨与龙公鬃根区域。脚本按原图 SHA-256 核验标注，从区域内的实际 RGBA 像素测量头宽和紫鬃，头宽比例上限仍为 `0.34`。其余 14 张图集继续使用头部锚点附近的透明度扫描。五张疾跑图集和对应锚点同步等比缩放，已导入的中位像素高度为 159–160 px。

```json
{
  "sheets": {
    "E-vfx-teleport-afterimage": {
      "sha256": "填写已逐格目检的瞬步 PNG 的 SHA-256（小写）",
      "character_free_cells": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
    },
    "E-vfx-parry-counter-flash": {
      "sha256": "填写已逐格目检的弹反 PNG 的 SHA-256（小写）",
      "character_free_cells": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
    }
  }
}
```

Gate 15 在 Godot 中通过实际招式输入检查立绘路由，用游戏字体核验 480、800 和 1280 像素宽度下长招名与描边的边界，并校核画布层级绑定。合包前的报告会标明白发特写正在使用回退路径。
