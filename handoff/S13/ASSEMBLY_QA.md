# Stage 13 总装送审

候审源码为 `s13/overhaul-rc @ 60e04331399b86f7fab644d3540ea8773da7ef4f`（Lane A `c653aa32` + Lane B `998b56c1` + Lane C `3a83f129` 三分支合装）。Windows EXE 和 PCK 保存在工作树的 `build/Stage13-Windows/`。包体与源提交、平台和渲染后端的绑定见 [release-hashes.json](release-hashes.json)。

| 文件 | 字节数 | SHA-256 |
| --- | ---: | --- |
| `FateCourtDuel.exe` | 109,268,480 | `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562` |
| `FateCourtDuel.pck` | 189,320,400 | `5c404a104c8a2d02e7da900e563723f806499c17a2c5a83bb85a155191075a88` |

## 八大痛点终审结论（1:1 逐条销号）

1. **白凝冰跑动踢踏舞已根除**：`pose_resolver` 跑动格绑定 `get_walk_distance()`（逐 tick 世界位移采样，含 pushbox/墙体修正），银发衣摆单向顺飘；`check-run-cycle.py` 14/14 全绿含 `E-bnb-run`/`E-bnb2-run` 连续帧；证据图 01 两组各 12 连续帧步幅推进平滑。
2. **防守/收尾鬼畜循环已根除**：`防御` 分支持 `S` 后 cell 恒定锁定（clamp 到末格），收手走独立 `防御恢复`（`GUARD_RELEASE_TICKS=12` 单向播放不回绕）。证据图 02 对 `fy/lg/bnb` 按住 S 逐帧采样 tick 4→192 cell 恒定唯一。
3. **一阶远程御冰 vs 二阶近战重剑反差达标**：bnb 普攻 `ranged_mode` 走 `spawn_ranged_normal`（冰梭/双冰棱/三连地刺/寒冰飞轮/擎天冰柱挑空/万剑冰葬），`resolve_strike`/`normal_box`/`melee_clash_box` 对远程普攻豁免近战判定，0/80/180/240px 全距离 route_mask=63 六连真连、J5 挑空接 J6 碎冰；bnb2 近战长剑 reach 115–148，不再截断。
4. **特效量级与方源防守画风统一**：`normal_fx_baked=false`，普攻/技能三层硬边像素冰晶爆发（VFX 渲染器分层重写）；方源 `guard_style:blood_ink_veil`、`parry_style:reversal_ward`，`defense_palette` 玄墨/暗红/银白/金（`#1A1216/#7E2A33/#B0403F/#E8E2D6/#C8A24B`），证据图 02 格挡帧 0 青绿 `#51A995` 像素。
5. **12 条音效告别电子激光**：`combat_sfx_synth.gd` 新增 12 个 `_gen_ice_*` 四层合成器（`ice_bolt/slash/shatter/freeze/beam/heavy/columns/burial/vortex/mist/swordwave/awaken`），QA 实测 1.5–3.5kHz 无 >40ms 纯音扫频、命中低频 <150Hz 能量充沛；视频音轨为实机触发 PCM 混音 AAC（mean -21.2dB / max -1.0dB，非静音无爆音）。
6. **方源主动变身已移除，仅保留春秋蝉复生**：`fy` manifest `awakening_form:-1`/`manual:"never"`，`manual_transform_disabled()`（base_profile_id=="fy" 亦覆盖旧 manifest）使 `can_awaken()`/`can_manual_transform()` 返回 false——满 300 气 HUD 无 J+K 觉醒角标、按 J+K/J+I 不变身（`transform_now` 落回站立）；`revive` 春秋蝉濒死触发复生至 50% hp_max（证据图 04 翠金墨红蝉翼序列）。龙公 `J+K` 孽龙变与三气归来、白凝冰 `J+K` 变龙人均不受影响。
7. **气槽经济对齐 BVN 报告**：`v5-combat.json`/`stage5c-combat.json` `start_qi:0`、`passive:0`，`arena.gd` 开局 0 气、站立移动 0 被动回气，QA 实测六连回气 64.6（BVN 55–75 区间）；演武训练场 `replenish_training_resources` 仍自动满气满血。黄金基线已按 APPROVAL 重录并通过两次 12/12 MATCH。
8. **血量四档精确锁定**：`ROUND_HP_TIERS=[100,200,300,500]`，设置项 min=100/max=500/choices=四档、←→ 方向键循环，`change_round_config` 按档跳转，`sanitize_field` 就近吸附；QA 实测实战 `hp_max` 精确 1000/2000/3000/5000，写 500 持久化重读仍为 500。证据图 05 含四档设置截图与 5000 HP + 0 气 HUD。

## 门禁

| 检查 | 结果 |
| --- | --- |
| Stage 13 源码及独立 PCK | `qa-stage13-overhaul` final+release exit=0；打包 `--main-pack` 复跑 stage13-overhaul / stage12-bainingbing / stage5c / stage5c-scale 全部 exit=0 |
| 跑动与比例 | 跑步及起停 14/14。源码及 PCK 普通比例 63/63、扩展比例 49/49、REALHEIGHT 7/7、CAMERA_EDGE_PASS |
| Stage 12、11、10、9、8、5、4 | Stage 12 白凝冰、Stage 11 全屏/ESC/平台 + 分辨率 32/32、Stage 10 BVN、Stage 9 `--strict-all`、Stage 8 设置与 Manifest、Stage 5C/5D、locomotion、Stage 4 首跑与重启均 exit=0 |
| 黄金回放与镜头 | 连续两次 12/12 MATCH（Stage 13 BVN 经济与零被动回气基线经 APPROVAL.json 批准重录）；camera-strict 27000/27000 MATCH |
| Hard AI | 真实 180 秒（10815t），两个种子逐 tick 回放一致，崩溃 0 |
| 发行与反自欺 | 独立目录 OpenGL 启动 exit=0、stderr 0 字节、host_appdata_unchanged=true。`audit-stage5d-anti-slop --require-pck` 15/15 PASS、0 WARN |
| 抓帧与视频 | 5 组高密度对照抓帧，H.264 60fps 视频 25.20 秒（1280×720）含实机 PCM 混音 AAC 音轨，完整解码通过 |

Stage 8 设置门禁为故意损坏的配置打印三条解析诊断（断言全过）。兼容性探针：`stage5a`/`stage4d-art`/`stage5b`/`stage3c-mobility` 为旧版断言与 Stage 13 有意行为漂移（详见 [qa/results.json](qa/results.json)，与 S12 同类）；`stage3c-matrix` 报 `input_mismatches=120`，经逐案排查为既有固件工件——合成 `play()+elapsed` 时间扭曲路径在注入按键后一拍采样 `move_id`，而缓冲连段按 authored beat tick 提交；同代码在 s12 基线复跑同样 120，直连探针证实 `砍2→砍3` 在 commit elapsed=15 正常触发。

## 视觉证据

1. [bnb/bnb2 连续奔跑帧（0 踢踏舞）](visual-proof/01_bnb_and_bnb2_smooth_run_consecutive_frames.png)
2. [按住 S 3 秒架盾锁死 + 方源玄墨血罡护盾](visual-proof/02_guard_hold_3sec_locked_and_fy_blood_ink_shield.png)
3. [一阶中远距御冰 J1→J6 六连与三层冰爆特效](visual-proof/03_bnb_stage1_ranged_ice_combo_j1_to_j6_and_vfx.png)
4. [二阶赤角龙人贴身四重剑罡 + 方源春秋蝉复生](visual-proof/04_bnb2_melee_heavy_sword_and_fy_cicada_rebirth.png)
5. [BVN 四档血量/0 气 HUD/12 条 ice_* 频谱对照](visual-proof/05_bvn_qi_settings_500hp_and_audio_spectrum.png)

[25.20 秒实机视频](visual-proof/stage13_showcase_with_audio_60fps.mp4) 由同一 OpenGL 视口按战斗 tick 顺序采集，画面保留硬边原像素，音轨为实机触发音效采样混音。抓帧源图与逐帧哈希见 [frames.json](visual-proof/frames.json)。
