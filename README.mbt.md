# MoonBeat Core（月拍内核）

纯 MoonBit 实现的节奏游戏谱面解析与判定计分内核。
支持 Phigros 风格 JSON 谱面的最小子集，提供类型安全 AST、事件驱动的判定状态机与计分统计，
可编译到 wasm / wasm-gc / js / native。

> **这是一个库，不是游戏。** 渲染、音频与输入由宿主应用负责。

> 当前状态：可运行原型（判定 / 计分 / 解析器已实现，19 个测试全绿）。

## 目录结构

```
moonbeat-core/
├── moon.mod / moon.pkg
├── README.md / README.mbt.md
├── LICENSE                 # MIT
├── THIRD_PARTY.md          # 参考与合规声明
├── fixtures/mini.phi.json  # 示例谱面
├── core/                   # 谱面数据模型、判定状态机、计分
├── parse/                  # 官谱 JSON 解析
├── time/                   # 拍数 / 时间换算
└── cmd/judge/              # 端到端 CLI demo（native + wasm，从文件路径读谱面）
```

## Scope（已实现）

- `time`：官谱 T 单位换算 `t * 1.875 / bpm`，offset 处理
- `core`：NoteKind(Tap/Hold/Flick)、Note、JudgeLine、Chart 类型
- `core`：判定状态机 `grade(delta)` → Perfect/Good/Bad/Miss，`apply(state, judgement)` 纯函数更新
- `core`：准确率（Perfect=1.0 / Good=0.6 / Bad=0.2）与分数（0.9×准确率 + 0.1×最大连击占比，满分 1,000,000）
- `parse`：`@json` 解析官谱子集，`Result[Chart, String]` 明确报错
- 多目标构建：wasm / wasm-gc / js / native

## Non-goals（明确不做）

- Drag 音符（type=2，解析时明确报错拒绝）
- 谱面事件（移动 / 旋转 / 透明度 / 速度）
- 音频播放、渲染、输入处理、完整游戏逻辑
- 任何游戏本体素材或真实谱面数据

## 用法

```moonbit
// 解析
let chart = @parse.parse_chart(json_string)
// 判定（delta 为秒）
let judgement = @core.grade(0.05)       // Perfect
let state = @core.apply(@core.initial_state(), judgement)
// 计分
let sc = @core.score(state, total_notes)
```

## 本地开发

```bash
# 库保持四目标；检查与测试覆盖全部后端
moon check --deny-warn --target all
moon test  --deny-warn --target all
```

### 运行 CLI demo

CLI 用于演示「解析 → 判定 → 计分」全链路。它依赖 `async/fs` 读文件，
该库仅支持 **native 和 wasm** 后端，故 CLI 限定这两个目标；
库包（core/parse/time）仍是四目标（wasm/wasm-gc/js/native），不受影响。

```bash
# 从文件路径读取谱面（native 或 wasm 均可）
moon run --target native cmd/judge fixtures/mini.phi.json
moon run --target wasm   cmd/judge fixtures/mini.phi.json
# 输出：parsed 1 line(s), 5 note(s) / score: 1000000

# 不带参数时使用内置示例谱面（向后兼容）
moon run --target wasm cmd/judge
```

注意：
- `moon run cmd/judge` 不带 `--target` 会走默认 wasm，此时**可以运行**（CLI 已支持 wasm）；
  但显式写清目标更稳妥。
- `js` / `wasm-gc` 构建正常，但产物中**不含 CLI**——`async/fs` 在这两个后端是
  `unimplemented`，无法读文件。库的解析/判定/计分功能在所有四目标均可用。

### 用沙箱策略运行 wasm demo

`moonrun` 支持 `--policy` 限制 wasm 的宿主访问。仓库提供两个等价脚本，
都会构建 wasm、生成只放行 `fixtures` 目录的临时策略、运行后自动清理：

```powershell
# PowerShell（Windows 默认终端，先 cd 到项目根）
powershell -File .\scripts\run-wasm-with-policy.ps1
powershell -File .\scripts\run-wasm-with-policy.ps1 fixtures/mini.phi.json   # 指定谱面
# 也可从任意目录用绝对路径调用，脚本会自定位项目根
```

```bash
# Git Bash / Linux / macOS
sh scripts/run-wasm-with-policy.sh
sh scripts/run-wasm-with-policy.sh fixtures/mini.phi.json
```

脚本可从任意目录调用（自定位项目根）。输出中 `runtime` 一栏会显示实际使用的
`moonrun` 路径；若把策略改成 `{"fs":{}}`，则会看到 `Sandbox policy blocked file read`，
证明文件访问来自 moonrun 宿主、且可被策略约束。

## 待完善（后续步骤）

- [x] `cmd/judge` 从文件路径读取谱面（native-only + async/fs；内置示例作为无参数回退）
- [ ] Hold 中途判定 / Flick 方向判定（当前简化为时间点判定）
- [ ] JS/WASM 导出 API，供前端调用
- [ ] 更多 fixture 与覆盖率分析（`moon coverage`）
- [ ] 发布到 Mooncakes 并提交赛事验收

## 参考与致谢

见 [THIRD_PARTY.md](THIRD_PARTY.md)。主参考为 TeamFlos/phira（仅参考分层设计与判定规则，未复制代码）。

## 许可证

MIT © 2026 苹果喵喵
