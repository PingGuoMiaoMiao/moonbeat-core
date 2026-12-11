# MoonBeat Core（月拍内核）

[TeamFlos/phira](https://github.com/TeamFlos/phira) 游玩核心的 **MoonBit 一比一移植**：
把 phira 的关键帧动画、判定线变换、判定与计分逐函数翻译到 MoonBit。
渲染与音频由宿主 JS 负责，内核只做状态计算。可编译到 wasm / wasm-gc / js / native。

> **这是一个库，不是游戏。** 渲染、音频与输入由宿主应用负责。

> 许可：**GPL-3.0-only**（因移植 GPL 的 phira，依其条款同许可发布，见 [THIRD_PARTY.md](THIRD_PARTY.md)）。

> 移植方案见 [phira-moonbit-port-plan.md](phira-moonbit-port-plan.md)。

## 目录结构

```
moonbeat-core/
├── moon.mod / moon.pkg
├── README.md / README.mbt.md
├── LICENSE                 # GPL-3.0-only 全文
├── THIRD_PARTY.md          # phira 移植来源与合规声明
├── phira-moonbit-port-plan.md # 一比一移植方案（源码调研 + 模块映射）
├── fixtures/               # mini.phi.json（CLI 示例）/ playable.phi.json（可玩谱面）
├── core/                   # 谱面数据模型、判定状态机、计分
├── parse/                  # 官谱 JSON 解析
├── time/                   # 拍数 / 时间换算
├── cmd/judge/              # 端到端 CLI demo（native + wasm，从文件路径读谱面）
├── port/                   # phira 游玩核心的一比一 MoonBit 移植（判定/动画/谱面/帧导出）
├── web/                    # JS 导出包 + 可玩网页版前端
│   ├── lib.mbt             #   #export_name 导出内核 API（iife → globalThis）
│   └── public/             #   index.html / app.js / style.css / web.js / chart.js
└── scripts/                # play.ps1 / play.sh（启动游戏）、gen-playable-chart、e2e-web
```

## Scope（已实现）

- `time`：官谱 T 单位换算 `t * 1.875 / bpm`，offset 处理
- `core`：NoteKind(Tap/Hold/Flick)、Note、JudgeLine、Chart 类型
- `core`：判定状态机 `grade(delta)` → Perfect/Good/Bad/Miss，`apply(state, judgement)` 纯函数更新
- `core`：准确率（Perfect=1.0 / Good=0.65 / Bad=0，对齐 phira）与分数（0.9×准确率 + 0.1×最大连击占比，满分 1,000,000）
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

### 0. 前置条件

安装 MoonBit 工具链（含 `moon` / `moonc` / `moonrun`），并确认版本：

```powershell
moon --version
moonc --version
moonrun --version   # 若不在 PATH，脚本会自动到 ~/.moon/bin 查找
```

本文命令均在**项目根目录** `moonbeat-core/` 下执行：

```powershell
cd C:/Users/chen/WorkBuddy/2026-12-10-10-25-17/moonbeat-core
```

> 下面以 Windows PowerShell 为例；Git Bash / Linux / macOS 用对应的 bash 命令即可，
> `moon` 子命令本身跨平台一致。

### 1. 检查与测试（四目标）

```powershell
moon check --deny-warn --target all
moon test  --deny-warn --target all
```

预期：检查无警告；测试在 `wasm / wasm-gc / js / native` 每个后端都是 `19 passed, 0 failed`。

### 2. 运行 CLI demo（端到端：解析 → 判定 → 计分）

CLI 用于演示从谱面文件到分数的完整链路。它依赖 `async/fs` 读文件，
该库只实现了 **native 和 wasm** 后端，所以 CLI 限定这两个目标；
库包（core / parse / time）仍是四目标，不受影响。

```powershell
# 方式 A：native，从文件读谱面（最快，不需要 moonrun）
moon run --target native cmd/judge fixtures/mini.phi.json

# 方式 B：wasm，从文件读谱面
moon run --target wasm cmd/judge fixtures/mini.phi.json

# 方式 C：不带参数，使用内置示例谱面（native / wasm 都支持）
moon run --target native cmd/judge
moon run --target wasm cmd/judge
```

预期输出（两种后端一致）：

```
=== MoonBeat Core demo ===
source: fixtures/mini.phi.json
parsed: 1 line(s), 5 note(s)
judgement: perfect=5 good=0 bad=0 miss=0
combo: max=5
accuracy: 1
score: 1000000
```

> `moon run cmd/judge` 不带 `--target` 默认走 wasm，也能运行，但显式写清目标更稳妥。
> `js` / `wasm-gc` 构建正常，但产物**不含 CLI**——`async/fs` 在这两个后端是
> `unimplemented`，无法读文件；库的解析 / 判定 / 计分在四目标均可用。

### 3. 用沙箱策略运行 wasm demo（验证文件访问可控）

`moonrun --policy` 可以限制 wasm 的宿主访问。仓库提供两个等价脚本，
自动构建 wasm、生成只放行 `fixtures` 目录的临时策略、运行后清理：

```powershell
# PowerShell（Windows）
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\run-wasm-with-policy.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\run-wasm-with-policy.ps1 fixtures/mini.phi.json
# 从任意目录调用也可以：用绝对路径，脚本会自定位项目根
```

```bash
# Git Bash / Linux / macOS
sh scripts/run-wasm-with-policy.sh
sh scripts/run-wasm-with-policy.sh fixtures/mini.phi.json
```

输出会多出几行元信息：

```
runtime : C:\Users\chen\.moon\bin\moonrun.exe
module  : _build/wasm/debug/build/cmd/judge/judge.wasm
policy  : fs.read = [fixtures]
chart   : fixtures/mini.phi.json
---
```

把脚本里的策略临时改成 `{"fs":{}}`，会看到 `Sandbox policy blocked file read`，
说明文件访问由 moonrun 宿主提供、且可被策略约束。

### 4. 作为库依赖使用

已发布到 Mooncakes：`PingGuoMiaoMiao/moonbeat-core`（0.1.0）。

```powershell
moon add PingGuoMiaoMiao/moonbeat-core
```

然后在新包的 `moon.pkg` 中声明依赖：

```moonbit
import PingGuoMiaoMiao/moonbeat-core/core
import PingGuoMiaoMiao/moonbeat-core/parse
```

### 5. 目标支持一览

| 包 | wasm | wasm-gc | js | native |
|---|---|---|---|---|
| core / parse / time（库） | ✅ | ✅ | ✅ | ✅ |
| cmd/judge（CLI，读文件） | ✅ | ❌ | ❌ | ✅ |

### 6. 常见问题

- `no such file` / 读不到谱面：确认路径相对**项目根目录**，或传绝对路径。
- wasm 运行报文件权限错：用第 3 节的 policy 脚本，不要用裸 `moonrun`。
- 想改判定窗口 / 计分权重：改 `core/judge.mbt`、`core/score.mbt`，记得同步测试。

## 可玩网页版（Web Demo）

内核虽然是库，但仓库附了一个**真正能玩的下落式音游演示**（无轨道网格），
谱面解析、判定线变换、判定与计分全部由 MoonBit 内核逐帧计算，浏览器端
只负责把矩阵画出来、合成音与转发输入。

界面按 **phira 的绘制代码**还原，不是「风格参考」：

- **音符贴图**：直接使用 phira 默认 respack 的 `click / drag / flick / hold`，
  绘制方式照 `core/note.rs`：`draw_center` 的 `dest = 2 × note_width`，
  `note_width = 0.13175016 × note_scale`（`NOTE_WIDTH_RATIO_BASE`）
- **Hold**：按 respack `holdAtlas [50, 50]` 把 `hold.png`（1000×1100）切成
  头 / 身 / 尾三段，头画在 `bottom - headH*2`、尾画在 `top`，与 `hold_head_rect`
  / `hold_body_rect` / `hold_tail_rect` 一一对应
- **判定线**：`draw_line(-len, 0, len, 0, thickness, color)` 的实心四边形
  （`len = 4.0 × line_length_scale`，`thickness = 0.0100`）+ 一层渐变 bloom
- **打击特效**：`hit_fx.png` 的 8×7 帧图谱按时间推进播放（`hitFx: [8, 7]`、
  `hitFxScale: 0.9`），`lighter` 混合，Perfect 金 / Good 蓝
- **HUD**：右上 7 位分数 + 下方准度、居中 combo（≥3 显示）、顶部贯穿进度条、
  左下曲名 / 右下难度，位置对齐 `scene/game.rs` 的 `ui()`
- **投影**：phira 相机 `zoom = (1, -asp)` 且 `W = asp · H`，两轴统一按 `W/2`
  缩放——这也是之前 y 轴按 `H/2` 缩放导致音符纵向位置偏掉的原因

贴图**不入库**：`scripts/fetch-respack.mjs` 在本地拉取（`web/public/respack/`
已进 `.gitignore`），上游美术归其作者所有（respack 署名 `星鹿ELEC` 等）。
拉不到时渲染器自动退回矢量绘制，页面照常可玩。音频仍由 Web Audio 实时合成。

一键启动（自动构建内核 → 起本地服务器 → 打开独立游戏窗口）：

```powershell
# Windows：Chrome/Edge 独立窗口，关掉游戏后回到终端按 Ctrl+C 停服务器
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\play.ps1
```

```bash
# Git Bash / Linux / macOS
sh scripts/play.sh
```

然后用 **D / F / J / K** 按拍击打，或者直接用**鼠标 / 手指**点在音符上（鼠标也走
phira 的触摸路径）。两种输入同时生效，规则都照 phira 原样：

- **键盘**：按键不区分位置，每次按键命中「最靠前且未判定的 click / hold」，命中与否
  只看它和当前音乐时间的距离。四个键只是手感分区，和音符横向位置无关。
- **触摸**：按下的位置会经各判定线的**逆矩阵**变回线局部坐标，横向偏差超过
  `X_DIFF_MAX = 0.23625` 就点不中；多指同时按下各判各的；快速划过 flick 由
  `FlickTracker` 识别（阈值 `0.8 × 275 / 386`，连续两次采样方向一致且速度足够）。

内置谱面 `fixtures/playable.rpe.json` 约 70 秒 / 107 音符 / BPM 120。

原理：`web/` 是一个 `foreign_library`（仅 js 目标），用 `#export_name` 把内核
以 iife 形式挂到 `globalThis`；`web/public/app.js` 只做三件事——把内核给的矩阵
画出来、放合成音、把按键和指针坐标丢回内核。

### 内核驱动渲染与判定（`port/` 包）

网页版现在**不再自己算音符位置，也不再自己判定**。`port/` 是把 phira 游玩核心
一比一翻译成 MoonBit 的包（详见 `phira-moonbit-port-plan.md`）：

| 文件 | 对应 phira | 内容 |
|---|---|---|
| `port/tween.mbt` | `core/tween.rs` | 33 个缓动函数 |
| `port/anim.mbt` | `core/anim.rs` | `Anim<T>` 关键帧 + `next` 叠加链 + ClampedTween |
| `port/object.mbt` | `core/object.rs` | `Object` / `CtrlObject` 变换通道 |
| `port/time.mbt` | `time.rs` | TimeManager（时钟由宿主注入） |
| `port/judge.mbt` | `judge.rs` | 判定窗口、`JudgeStatus`（含 5 字段 `Hold`）、`JudgeInner` 计分 |
| `port/session.mbt` | `judge.rs` | **判定主循环**：逐行 note 游标、hold 中途/松手判定、自动 miss、drag/flick 预判定、**触摸多点路径**、commit 顺序 |
| `port/flick.mbt` | `judge.rs` | `FlickTracker`（手势速度/方向识别） |
| `port/matrix.mbt` | `Matrix` 用法 | 2D 仿射矩阵（旋转/缩放/平移/翻转） |
| `port/bpm.mbt` | `core.rs` | `Triple` + `BpmList`（拍数 ↔ 秒） |
| `port/note.mbt` | `core/note.rs` | `NoteKind` / `init_ctrl_obj` / `now_transform` / 渲染剔除 |
| `port/line.mbt` | `core/line.rs` | 判定线父级链、`fetch_rot/fetch_pos`、incline、线长线宽 |
| `port/chart.mbt` | `core/chart.rs` | 编排 + **帧导出**（`chart_frame`） |
| `port/rpe.mbt` | `parse/rpe.rs` | RPE 谱面解析、事件→关键帧、速度积分→线高度 |

每帧的调用链：

```text
mb_port_frame(id, t, aspect, alpha, note_width)
  -> chart_update -> line_set_time -> anim_set_time
  -> chart_frame  -> note_render  -> note_now_transform
返回 { lines:[{矩阵,线长,线宽,颜色,AP/FC 标记}], notes:[{仿射矩阵,透明度,尺寸,hold 上下沿}] }

mb_judge_update(id, t) / mb_judge_key(id, t) / mb_judge_release(id)
  -> session_update / session_key_down / session_key_up
  -> session_emit -> judge_commit -> judge_score / judge_accuracy
返回 [{g:判定,x:音符横向位置,d:偏移}] + stats{score, acc, combo, p/g/b/m}

mb_judge_touch_down/move/up(id, pointer, x, y, t)
  -> session_touch_down/move/up -> touch_judge（逐线逆矩阵 → 线局部坐标 → 排序候选）
  -> FlickTracker::push（move 时判断是否构成一次划动）
```

前端拿到的 `a,b,c,d,tx,ty` 直接喂 `ctx.setTransform(a,b,c,d,e,f)`，所以旋转、
倾斜（incline）、above/below 翻转都是内核算的；判定事件里的 `x` 直接决定打击
特效的落点。JS 没有一处时间、位置、命中窗口或计分数学。

导出的帧 API：

| 导出 | 说明 |
|---|---|
| `mb_port_load(json)` | 解析 RPE 谱面并缓存，返回句柄（-1 = 失败） |
| `mb_port_error()` | 上次解析错误信息 |
| `mb_port_end(id)` / `mb_port_count(id)` / `mb_port_lines(id)` | 时长 / 音符数 / 判定线数 |
| `mb_port_frame(id, t, aspect, alpha, note_width)` | 整帧渲染状态（JSON） |
| `mb_port_schedule(id)` | 音符时间表（时间/类型/hold 结束/x，供 HUD 与分析用） |

导出的判定 API（全部对应 `port/session.mbt`）：

| 导出 | 说明 |
|---|---|
| `mb_judge_new(id)` | 为已加载的谱面创建判定会话 |
| `mb_judge_reset(id)` | 清空判定、游标与按键状态 |
| `mb_judge_key(id, t)` | 按下（`keys_down` 路径：命中最早未判定的 click/hold） |
| `mb_judge_release(id)` | 松开（hold 松手检测依赖这个计数） |
| `mb_judge_update(id, t)` | 跑一帧判定，返回本帧判定事件 `[{g,x,d,n}]`（`g = -1` 表示 hold 开始） |
| `mb_judge_stats(id)` | 分数 / 实时准确率 / combo / P·G·B·M 计数（JSON） |
| `mb_judge_config(id, speed, aspect)` | 设置 `res.config.speed` 与屏幕宽高比（触摸路径靠 aspect 求逆矩阵） |
| `mb_judge_touch_down(id, pointer, x, y, t)` | 指针按下，`x`/`y` 是 NDC（-1..1，y 向上），返回判定事件 |
| `mb_judge_touch_move(id, pointer, x, y, t)` | 指针移动，可能触发一次 flick |
| `mb_judge_touch_up(id, pointer)` | 指针抬起/取消，返回仍按住的指针数 |

判定语义严格照搬 phira：click 窗口 `LIMIT_BAD = 0.22s`、hold 起手 `LIMIT_GOOD = 0.16s`、
松手容忍 `UP_TOLERANCE = 0.05s`、hold 尾到达 `LIMIT_BAD` 内即锁定、drag/flick 在
有按键按下或指针停在音符上时预判定为 Perfect、miss 的 commit diff 固定 0.25。
触摸路径另有 phira 的细节：横向容差 `X_DIFF_MAX`、早判补偿 `EARLY_OFFSET = 0.07`、
flick/drag 可提前 `LIMIT_GOOD`、候选排序 `dt + max(dist/0.13175 - 1, 0) × 0.2`、
指针原地不动的 hold 算「仍按住」。JS 侧只剩「把事件画成特效」。

谱面：网页版读 `fixtures/playable.rpe.json`（RPE 格式，107 音符 / 约 70 秒）。
它由 `scripts/phi-to-rpe.mjs` 从 `playable.phi.json` 转换生成，注意两个格式的
音符类型编号不同（Phi 3 = Hold，RPE 2 = Hold），脚本里用 `TYPE_MAP` 显式映射。

音频用 Web Audio 合成，不含任何外部音乐素材，无版权风险。

> 必须通过本地服务器访问（`file://` 会被浏览器拦截脚本加载），`play.ps1` 已处理。
> 端到端验证脚本：`node scripts/e2e-web.mjs`（单指针游玩）与
> `node scripts/e2e-touch.mjs`（真实双指触摸），均需先启动服务器与本机 Chrome。

## 待完善（后续步骤）

- [x] `cmd/judge` 从文件路径读取谱面（native + wasm / async/fs；内置示例作为无参数回退）
- [x] 发布到 Mooncakes `0.1.0`（`PingGuoMiaoMiao/moonbeat-core`）
- [x] JS 导出 API 供前端调用 + 可玩网页版（`web/`，iife 全局函数）
- [ ] 提交赛事验收（本人完成：入群改昵称 + 填报名表，见 `step6-publish-and-submit.md`）
- [x] Hold 中途判定 / Flick 方向判定（已搬进 `port/session.mbt`：hold 松手检测、
  drag/flick 预判定、自动 miss、commit 顺序全部对齐 phira `Judge::update`）
- [x] 画面按 phira 绘制代码还原（respack 贴图 / hold 三段切片 / hit_fx 8×7 图谱 /
  统一 `W/2` 投影 / HUD 位置）
- [x] 触屏 / 多点触摸路径（`port/flick.mbt` 的 `FlickTracker` + `session_touch_*`；
  指针位置参与 hold 松手与 drag/flick 预判定，多指各判各的）
- [x] Hold 持续期沿光柱的周期火花（`port/session.mbt` 按 `HOLD_PARTICLE_INTERVAL /
  speed` 推进游标并导出 `GRADE_HOLD_PARTICLE`；宿主按音符矩阵定位火花）
- [ ] 谱面 `effects` 粒子系统与 `bezier != 0` 自定义贝塞尔缓动
- [ ] `text` / `gif` / `paint` 判定线类型与 `attachUI`
- [ ] 更多 fixture 与覆盖率分析（`moon coverage`）

## 参考与致谢

本项目是 TeamFlos/phira 游玩核心的 MoonBit 翻译/改编作品，逐函数移植了动画、变换、
判定与计分逻辑，依 GPL-3.0 保留上游版权。格式规范引用 phira-docs（CC-BY-4.0）。
完整来源与许可见 [THIRD_PARTY.md](THIRD_PARTY.md)。

## 许可证

GPL-3.0-only © 2026 苹果喵喵。因移植 TeamFlos/phira（GPL-3.0-only），本项目整体以
相同许可发布；上游版权归 TeamFlos 及 phira 贡献者所有。全文见 [LICENSE](LICENSE)。
