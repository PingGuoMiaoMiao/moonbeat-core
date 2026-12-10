# 参考来源与合规声明

本项目采用 MIT 许可，与下列项目无代码继承关系。

- **TeamFlos/phira**
  https://github.com/TeamFlos/phira
  引用版本：commit `36d2669e2e3a2c17dba21bf7d1f868d00b1052ce`（2026-12-10 查阅）
  许可：GPL-3.0-only
  参考内容：
    - 判定窗口数值的设计思路（Perfect ±80ms、Good ±160ms、Bad ±220ms）
    - 「准确率 + 最大连击」评分权重的设计思路
    - `prpr` 核心库与 `core` / `parse` / `judge` / `time` 分层的组织方式
  说明：**本项目未复制、翻译或改编其源代码；全部逻辑由 MoonBit 独立实现。**

- **TeamFlos/phira-docs**
  https://github.com/TeamFlos/phira-docs
  引用版本：commit `ac0f966f11ed8a63af9ebcea524dd72d7558cc79`
  许可：CC-BY-4.0
  参考内容：Phigros 官谱 JSON 格式规范
    （`formatVersion` / `offset` / `judgeLineList` / 时间单位 `1.875/bpm`）。
  格式规范作为事实引用，并依 CC-BY-4.0 署名。

本项目与 Pigeon Games、TeamFlos 无关联，不包含任何游戏本体素材、谱面资源或逆向内容。
