# Changelog

本项目版本日志参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/) 规范编写。

## [0.1.0-alpha] - 2026-12-08（Fatebound Alpha0.1）

首个基于 Stage 8 重构基线的公开 Windows x64 预发布试玩版本。

### Added
- **版本标识与发版工具链**：
  - 在 `project.godot` 与 `export_presets.cfg` 中正式接入 `0.1.0-alpha` / `Fatebound Alpha0.1` 版本元数据。
  - 在主标题页右下角加入「暗金玄玉」风格 `Fatebound Alpha0.1` 版本徽标。
  - 新增可复现 Windows 发行打包脚本 `tools/package_release.ps1`（自动导出 `.exe` + `.pck`、生成中文快速上手指南 `README-PLAY.txt`、打包 `Fatebound-Alpha0.1-win64.zip` 并输出 `SHA256SUMS.txt`）。
  - 新增 `docs/releases/Fatebound-Alpha0.1.md` 与 `CHANGELOG.md`，并更新 GitHub 仓库主页 `README.md`。
- **通用数据驱动角色引擎（`FighterManifest`）**：
  - 支持以 `data/fighters/<id>/manifest.json` 搭配无状态阶段/反制/AI 处理器驱动任意形态链、普攻段数与专属量表，验证零修改核心代码接入第三角色原型。
- **「暗金玄玉」全套模块化 UI 与四标签设置中心**：
  - 标题页、选人页、战斗 HUD、暂停招式表、结算页与演武场折叠抽屉全面升级为统一「暗金玄玉」设计令牌。
  - 四标签设置中心支持键盘 + 手柄双设备 10 槽位改键（含 0.35 死区、冲突告警、同玩家互换与多步 Undo）、4 档分辨率与 2× 整数像素缩放、`Alt+Enter` 全屏切换、四轨混音（Master / BGM / SFX / Voice）与 `SettingsStore` Schema v8 坏档自愈持久化。
- **演武训练场增强**：
  - 支持 5+1 档假人行为、判定框与攻防帧差显示（`+F / 0F / -F`）、四档距离一键重摆（92 / 160 / 320 / 650）、单帧步进与五形态即时切换。
- **Stage 8 零回归质量门禁体系**：
  - 12 组 60Hz 固定帧黄金标准对局（G1–G12）与 3×12 镜头/展示隔离校验，配合设置单元测试、角色扩展性测试与 15 项反偷工门禁。

### Changed
- **龙公三阶「三气归来」（`lg3`）全面校准**：
  - 完成 15 张图集姿态校准与觉醒普攻裂空特效强化，统一 `lg_berserk_ticks = 480` 与 `lg2` 空中追击停靠距离（消除反手跳砍盲区）。
- **`.gitignore` 发版卫生加固**：
  - 显式忽略 `dist/`、`release/`、`*.exe`、`*.pck`、`*.zip`，避免大体积构建产物进入 Git 历史。
