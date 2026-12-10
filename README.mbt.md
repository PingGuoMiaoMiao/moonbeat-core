# MoonBeat Core（月拍内核）

纯 MoonBit 实现的节奏游戏谱面解析与判定计分内核。
支持 Phigros 风格 JSON 谱面的最小子集，提供类型安全 AST、事件驱动的判定状态机与计分统计，
可编译到 wasm / wasm-gc / js / native。

> **这是一个库，不是游戏。** 渲染、音频与输入由宿主应用负责。

> 当前状态：骨架阶段（Step 2）。判定 / 计分 / 解析器将在后续步骤实现。

## 目录结构

```
moonbeat-core/
├── moon.mod / moon.pkg
├── README.md / README.mbt.md
├── LICENSE                 # MIT
├── THIRD_PARTY.md          # 参考与合规声明
├── core/                   # 谱面数据模型、判定状态机、计分
├── parse/                  # 官谱 JSON 解析
├── time/                   # 拍数 / 时间换算
└── cmd/judge/              # 极薄 CLI demo，不是游戏本体
```

## Scope

- 解析 Phigros 官谱 JSON 的最小子集（Tap / Hold / Flick）
- 事件驱动的判定状态机（Perfect / Good / Bad / Miss、Combo）
- 准确率与分数统计
- 多目标构建：wasm / wasm-gc / js / native

## Non-goals

- Drag 音符（v1 明确报错拒绝）
- 谱面事件（移动 / 旋转 / 透明度 / 速度）
- 音频播放、渲染、输入处理、完整游戏逻辑
- 任何游戏本体素材或真实谱面数据

## 本地开发

```bash
moon check --target all
moon test  --target all
moon run   cmd/judge
```

## 参考与致谢

见 [THIRD_PARTY.md](THIRD_PARTY.md)。主参考为 TeamFlos/phira（仅参考分层设计与判定规则，未复制代码）。

## 许可证

MIT © 2026 苹果喵喵
