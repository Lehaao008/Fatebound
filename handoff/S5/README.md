# Stage 7 · S5 发布交接

发布分支为 s7/overhaul-rc。清单记录实际导出 Windows 包的源码提交 cebfeaf518780a3f4d2744f2f9f9265348ef0d4f，随后在同一分支提交验收记录和影像。源码提交包含依次合入 S1、S2、S3、S4 的四次合并。

## 验收

- 完整 Windows PCK 门禁为 **15/15 PASS，0 WARN，0 FAIL**。[门禁输出](qa/audit-stage5d.txt)
- 五形态的六击全部命中，根点横向锚定和命中特效位置均通过检查。合包后，普攻的垂直击退数据控制击飞，第五击在地面衔接，第六击独立命中也可击飞。[运行日志](qa/runtime-log.txt)
- 核心缩放 **45/45**，扩展缩放 **35/35**。旧动作图集按实际参考帧烘焙固定显示比例，龙公站立动作的中立身高按渲染采用的完整轮廓计量。五形态疾跑每圈 384.0 world px。[烘焙](qa/scale-bake.md) · [缩放运行日志](qa/scale-log.txt)
- M2 max_jump_pct 为 **0.0000%**，M3 RMS 为 **0.0063 屏幕 px**，M6 sep300 为 **0.2098**。严格模式官方合理性检查 6/6，契约检查 8/8。[指标报告](qa/metrics-s7.md)
- Hard AI 对战运行 **180.015 秒**，完成 10,815 个物理 tick、9,665 个模拟步和 3 局，崩溃 0 次。两个种子各重放 1,800 tick，逐 tick 哈希一致。[压测日志](qa/stress-log.txt) · [压测数据](../../reports/stage6-hard-stress-180s.json)
- 头部审查表内的 40 张图集全部通过 SHA-256 核验。发布 PCK 另跑一次带两项素材强制要求的 Stage 5C 检查，桌面 EXE 通过启动检查。[图集哈希](qa/head-sha256.txt) · [发布 PCK 检查](qa/pck-runtime-log.txt) · [桌面 EXE 检查](qa/desktop-exe-log.txt)

## Windows 发布包

工作区发布包在 build/Stage7-Windows/，桌面包在 D:\Lehaao\Desktop\宿命决战_王庭之役_最新正式版EXE\。桌面 build-manifest.json 与工作区 release-hashes.json 已按文件 SHA-256 复核。

| 文件 | 大小（bytes） | SHA-256 |
| --- | ---: | --- |
| FateCourtDuel.pck | 153,983,472 | EBAAC27407B160084499B8CC81E1377AC29B98FB954137A8DD4EBEF4F1CCE4C7 |
| FateCourtDuel.exe | 109,268,480 | D34D36F3BE1A6C49C56525AE86469B92E4F417DDF0B43CF00DD80C385C4B0562 |

PCK 哈希与两条旧版记录 C5B88839… 和 3611D50E… 均不同。[发布哈希清单](qa/release-hashes.json)

## S6 终审影像

Godot 4.7.2 使用桌面已核验的发布 PCK 渲染。关键帧索引记录每张画面的模拟 tick、形态、动作、双方距离、缩放和同源 PCK 哈希。[逐帧索引](visual-proof/frames.json)

| 文件 | 内容 |
| --- | --- |
| [疾跑连拍](visual-proof/run_garments_strip.png) | 五形态各四张疾跑关键帧 |
| [跳跃和空中受击连拍](visual-proof/jump_air_hit_scale_strip.png) | 站姿、起跳、空中起手、命中和落地 |
| [六连击接触连拍](visual-proof/normal_6hit_contact_strip.png) | 方源和龙公各六张实际命中帧 |
| [近远镜头连拍](visual-proof/camera_near_far_stage_strip.png) | 同一舞台从 1.05 拉远至 0.75，再回到 1.05 |
| [瞬步和空追连拍](visual-proof/shunpo_vanish_and_air_chase_strip.png) | 地面消失、到达闪光和残影，以及空追到达 |
| [实机 MP4](visual-proof/s7_live_showcase.mp4) | 疾跑、两套六连击、镜头缩放、瞬步与空追。20.30 秒，1600×1200，60 FPS，含立体声音轨 |
