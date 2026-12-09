# Stage 11 独立终审交接

试玩包来自 `s11/overhaul-rc` 的游戏源码提交 `dc2f8c91fcf1a0c6901471dff13fbbba7880bd6f`。交付物位于本工作树的 `build/Stage11-Windows`，并已部署到 `D:\Lehaao\Desktop\宿命决战_王庭之役_最新正式版EXE`。同一个 PCK 同步到 Stage 10、9、8、7、5 兼容目录。

- 16:9 与 16:10 均进入 Windows 原生全屏，经 OpenGL 抓拍主标题、24 槽选人和战场 HUD。1920×1080 的精确等比例逻辑画幅为 1072×603，2560×1600 为 960×600。两轴物理缩放相等，偏移均为零。实拍后恢复原显示模式 2560×1600 @ 300 Hz。
- Esc 在选人任意子态直接回主标题。K、2 与右键返回当前一方的上一选人步骤。旧版控件在 800×600 下仍接受快调音量坐标 `(638,183)`。
- 「真阳楼 · 飞阁仙台」取材自《蛊真人》中北原雪暴与王庭塔楼逐层凝聚的段落（本地原著第 53595、53738–53760 行）。连通的上下两层为游戏关卡设计。旧地图的两套 12 条严格回放均逐条匹配，镜头隔离通过。
- 新图实测双人登台、二层六连命中、格挡、下跳、走出台沿和 AI 登台。默认 1P 普攻仍为 J。旧存档中由默认值写入的整数缩放状态会回到自适应铺满，Stage 11 里主动选择复古模式后会保留此设置。
- 发行 PCK 的六连与图集测试通过。Stage 5D 审计 15/15，0 WARN。宿主存档目录前后 30 个文件的 SHA-256 一致。
- 桌面脚本连续运行两次 `-NoLaunch`。首次更新 PCK 与清单，第二次更新 0 个文件，桌面 EXE/PCK 与交付清单哈希一致。
- 单机 OpenGL 试玩包运行 180 帧并正常退出。Godot 退出时打印已在 Stage 10 对照包复现的 MP3 播放资源回收警告。

[发行哈希](qa/release-hashes.json) · [全屏实拍](visual-proof/01_true_fullscreen_16x9_16x10_no_blackbars.png) · [Esc 连续帧](visual-proof/02_select_esc_clean_return_proof.png) · [双层地图六格](visual-proof/03_guzhenren_2layer_platform_stage_combat_strip.png)
