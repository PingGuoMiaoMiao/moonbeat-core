# 来源与许可声明

本项目采用 **GPL-3.0-only** 许可，是 [TeamFlos/phira](https://github.com/TeamFlos/phira)
游玩核心的 MoonBit 翻译/改编作品。依 GPL-3.0 要求，本项目整体以同一许可发布，
并保留下列原始版权与署名。

## 主要来源：TeamFlos/phira（GPL-3.0-only）

- 仓库：https://github.com/TeamFlos/phira
- 引用版本：commit `36d2669e2e3a2c17dba21bf7d1f868d00b1052ce`（2026-12-10 查阅）
- 上游许可：GPL-3.0-only，版权归 TeamFlos 及 phira 贡献者所有
- 翻译/改编内容（逐函数移植到 `port/` 包）：
  - `prpr/src/core/tween.rs` → 33 个缓动函数
  - `prpr/src/core/anim.rs` → 关键帧动画 `Anim<T>` / 插值 / next 叠加链
  - `prpr/src/core/object.rs` → `Object` / `CtrlObject` 变换系统
  - `prpr/src/core/note.rs` → `NoteKind` / `Note` / 音符变换状态计算
  - `prpr/src/core/line.rs` → `JudgeLine` / 判定线变换
  - `prpr/src/core/chart.rs` → `Chart` 数据结构
  - `prpr/src/judge.rs` → `JudgeStatus` / `Judgement` / 判定窗口 / 计分公式
  - `prpr/src/time.rs` → `TimeManager`
  - `prpr/src/parse/rpe.rs` → RPE JSON 解析与事件到关键帧的映射
  - `prpr/src/particle.rs` → 粒子参数计算

  上述源码均为 GPL-3.0-only，本翻译作品依 GPL-3.0 第 0 条"改编作品"条款
  同样以 GPL-3.0-only 授权。本项目仓库内**不包含** phira 的贴图、音频、曲绘等
  美术资源：渲染代码（`web/public/app.js`）是本项目自己写的 Canvas 实现，
  它读取的贴图由使用者在本地运行 `scripts/fetch-respack.mjs` 时下载，
  下载目录 `web/public/respack/` 已在 `.gitignore` 中排除、不随仓库分发。

## 美术资源：phira 默认 respack（不入库，运行时下载）

- 来源：`TeamFlos/phira` 仓库 `assets/respack/`
  （`click.png` / `drag.png` / `flick.png` / `hold.png` / `hit_fx.png` / `info.yml`）
- 署名：`info.yml` 中声明的作者（`星鹿ELEC` 绘制、`不会读谱的FW小赵呀` 提供音效）
- 性质：这些美术资源归其原作者所有，**不是**本项目的 GPL-3.0 授权范围。
  本项目仅在本地运行时按需下载用于界面还原与自测，不复制进仓库、不再分发。
- 若需在自有项目中使用，请自行向上游取得授权；未下载时播放器自动退回
  本项目自己绘制的矢量音符，功能不受影响。

## 格式规范来源：TeamFlos/phira-docs（CC-BY-4.0）

- 仓库：https://github.com/TeamFlos/phira-docs
- 引用版本：commit `ac0f966f11ed8a63af9ebcea524dd72d7558cc79`
- 许可：CC-BY-4.0
- 参考内容：Phigros 官谱 JSON 格式规范
  （`formatVersion` / `offset` / `judgeLineList` / 时间单位 `1.875/bpm`）
- 格式规范作为事实引用，依 CC-BY-4.0 署名：TeamFlos/phira-docs 贡献者。

## 其他

本项目与 Pigeon Games（Phigros 著作权人）无关联，不包含任何游戏本体素材、
谱面资源或逆向内容。移植的是开源项目 phira 的逻辑代码，不是商业游戏内容。

GPL-3.0 全文见根目录 [LICENSE](LICENSE)。
