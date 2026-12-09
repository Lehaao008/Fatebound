# Stage 12 总装送审

候审源码为 `s12/overhaul-rc @ daabb166ba7bdbb54f8d5efccab65b661bfb49cb`。Windows EXE 和 PCK 保存在工作树的 `build/Stage12-Windows/`。包体与源提交、平台和渲染后端的绑定见 [release-hashes.json](release-hashes.json)。

| 文件 | 字节数 | SHA-256 |
| --- | ---: | --- |
| `FateCourtDuel.exe` | 109,268,480 | `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562` |
| `FateCourtDuel.pck` | 197,474,520 | `9b71c746802a7cae6fd05ef81e69d4235d31667e69242c493dc9faf801bcd3a7` |

## 素材与实机

- 兵装与动作表共 41 张。已测量 656 格，双形态 320 对同槽位图格逐像素不重复。头骨与全轮廓分别记录。4 格面部遮挡使用原尺寸人工定位，其他格使用像素分割。跑步和起停转身的原图领口、腰带、支撑足和手部经近邻重栅格，四张表全部达到既有步态门槛。
- J1 至 J6 使用各自的命中格。实机连段使用 `prefer_strike` 进入下段的压身格。白相普攻使用各自的图集刃光。独立挂载冰锥、风暴、冰棺、冰镜、仙蛇、冷眼、剑气、白相奥义及龙公紫金气柱等 18 张序列图。格挡、冰封和碎冰使用实机事件。
- 王庭、天庭与飞阁启用中远景 K=2、地面和平台 K=1 的近邻投影。天庭原尺寸登记曾触发兜底背景，更新尺寸与运行时哈希后复拍确认三图铺满两档视口。飞阁平台仍为 `y=-152`，实机验证起跳登台、格挡和下跳。
- 11 张定妆照已同步覆盖桌面预览。沿用原预览目录的 `idle_base_` 文件名，按工程素材 SHA-256 逐文件复核。桌面正式试玩版留待 T5 终审签收后部署。 [预览校验](qa/desktop-ui-preview.json)

## 门禁

| 检查 | 结果 |
| --- | --- |
| Stage 12 源码及独立 PCK | 默认 J / KP1、18 帧觉醒、取消与跳斩、龙公双变身与 240 防槽、白凝冰冻碎、选人／援护、训练场、平台及 1800 帧 AI 均通过 |
| Stage 12 素材完整性 | 41 张动作表、656 格地标、320 对独立帧、18 张特效表、11 张 UI。独立 PCK 实际加载 81 张图、41 份地标，缺件 0 |
| 跑动与比例 | 跑步及起停 14/14。源码及 PCK 普通比例 63/63、扩展比例 49/49、REALHEIGHT 7/7 |
| Stage 11 OpenGL | 1920×1080 与 2560×1600 均以窗口模式 3 独占全屏。ESC、平台、地面流程通过 |
| Stage 10、9、8、5、4 | Stage 10 BVN、Stage 9 `--strict-all`、Stage 8 设置与 Manifest、Stage 5C 严格素材与引擎、Stage 5D、locomotion、Stage 4 首跑和重启、Stage 5B 兼容跑、Stage 3C 移动与输入矩阵均退出 0 |
| 黄金回放与镜头 | 连续两次 12/12 MATCH。三组摄像机扰动共 27000/27000 MATCH |
| Hard AI | 真实 180 秒，两个种子逐 tick 回放一致，崩溃 0 |
| 发行与反自欺 | 独立目录 OpenGL 启动 exit=0、stderr 0 字节。Gate 15/15 PASS、0 WARN |
| 抓帧与视频 | 5 张原生 1280×720 视口拼图，H.264 视频 1421 帧、60fps、23.68 秒，完整解码通过 |

Stage 8 设置门禁为故意损坏的配置打印了三条解析诊断，195 项断言全部通过。额外探查的 Stage 5A 旧版回气、SI 和镜头断言退出 1，Stage 4D 旧版方源远程图集路径探针退出 5。日志与退出码见 [qa/results.json](qa/results.json)。

## 视觉证据

1. [白凝冰双形态选人、觉醒 HUD 和暂停出招表](visual-proof/01_select_24slot_bnb_and_jk_hud.png)
2. [一阶 J1–J6、冰锥、风暴、冰棺封冻与碎冰、冰盾](visual-proof/02_bnb_stage1_combo_and_ice_skills_strip.png)
3. [白相觉醒、孽龙气柱、三气归来](visual-proof/03_jk_transform_bnb2_and_dukelong_lg2_lg3_strip.png)
4. [二阶 J1–J6、白相仙蛇、冷眼、剑气和白相奥义](visual-proof/04_bnb2_distinct_combo_and_baixiang_skills_strip.png)
5. [四个角色实机同屏，王庭／天庭／飞阁平台](visual-proof/05_unified_stages_all_fighters_comparison.png)

[23.68 秒实机视频](visual-proof/stage12_showcase_60fps.mp4) 由同一 OpenGL 视口按战斗 tick 顺序采集，画面保留硬边原像素，视频轨没有音频。终看复核了白相各段普攻轮廓、冰封与碎冰、紫金气柱、白衣与战场分离及飞阁落脚。
