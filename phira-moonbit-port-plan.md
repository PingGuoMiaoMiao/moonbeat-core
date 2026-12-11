# MoonBeat Core → phira 核心一比一移植方案

> 目标：把 TeamFlos/phira 的**游玩核心**（谱面数据结构、关键帧动画系统、判定、
> 计分、时间管理）一比一翻译到 MoonBit，作为 MoonBit Hackathon 2026 参赛项目主线。
> 本方案基于对 phira 源码的**实际阅读**（非推测），下面标注了文件与行号。

---

## 0. 合规前置（必须先做，否则申报虚假）

phira 主仓库是 **GPL-3.0-only**。一比一翻译其源码 = 翻译/改编作品，
GPL 要求衍生项目整体以 GPL-3.0 授权并保留原版权声明。当前项目是 MIT，
且 README / THIRD_PARTY.md 写着"未复制、翻译或改编其源代码"——**必须改**。

| 项 | 当前 | 改为 |
|---|---|---|
| `moon.mod` license | MIT | GPL-3.0 |
| `LICENSE` | MIT 文本 | GPL-3.0 全文 |
| `THIRD_PARTY.md` | "未复制代码" | 如实声明：核心算法翻译自 phira（commit 36d2669…），GPL-3.0，保留原作者版权 |
| README 参考声明 | "仅借鉴布局" | 改为"移植/改编自 phira" |
| 已发布 Mooncakes 0.1.0(MIT) | — | 发布 0.2.0(GPL-3.0)，或下架旧版后重发 |
| 申报书口径 | 独立内核 | MoonBit 移植的 phira 游玩核心 |

> 学习用的 phira 源码与素材**不入库**，仅本地阅读理解后删除。

---

## 1. 源码调研结论（phira 游玩核心真实结构）

阅读范围：`prpr/src/` 共 42 个 .rs，重点读了约 6000 行核心代码。

### 1.1 数据模型（`core/note.rs`, `core/chart.rs`, `core/line.rs`, `core/object.rs`）

```
Chart {
  offset: f32,
  lines: Vec<JudgeLine>,
  bpm_list: BpmList,
  settings: ChartSettings,
  order: Vec<usize>,          // z-index 排序
  attach_ui: [Option<usize>; 7],
}
NoteKind = Click | Hold{end_time,end_height} | Flick | Drag   // 四种，order: Hold0 Drag1 Click2 Flick3
Note { object:Object, kind, hitsound, time:f64, height:f64,
       speed:f64, above:bool, fake:bool, judge:JudgeStatus, ... }
JudgeLine { notes:Vec<Note>, color:Anim<Color>, z_index:i32,
            object:Object, ... }          // 判定线自身也是可动画对象
Object { alpha:AnimFloat, scale:AnimVector,
         rotation:AnimFloat, translation:AnimVector }         // 旋转单位：度
CtrlObject { alpha, size, pos, y }                             // 音符控制对象
```

### 1.2 关键帧动画系统（`core/anim.rs`, `core/tween.rs`）——最核心

```
Keyframe<T> { time:f64, value:T, tween:TweenId }
Anim<T> { time, keyframes:[Keyframe<T>], cursor:usize, next:Option<Box<Anim<T>>> }
```
插值算法（`now_opt_inner`，anim.rs:109-121）：
- 找到 cursor 所在的区间 `[kf1, kf2]`
- `t = (time - kf1.time) / (kf2.time - kf1.time)`
- 用 **kf1 的 tween 函数**：`T::tween(v1, v2, tween.y(t))`
- `next` 链：`a(t) = a.keyframes(t) + a.next(t)`（动画可叠加）

TweenId 0..32（tween.rs:100-113）：
- 0=恒0, 1=恒1, 2=线性
- 3-32 = sine/quad/cubic/quart/quint/expo/circ/back/elastic/bounce × {In,Out,InOut}

`Object.now()` = `now_rotation() × now_translation()`；translation.y 除以 aspect_ratio。

### 1.3 判定（`judge.rs`）

```
常量：LIMIT_PERFECT=0.08, LIMIT_GOOD=0.16, LIMIT_BAD=0.22,
      UP_TOLERANCE=0.05, EARLY_OFFSET=0.07, FLICK_SPEED_THRESHOLD=0.8
JudgeStatus = NotJudged | PreJudge | Judged | Hold{perfect,at,diff,pre,up_time}
Judgement = Perfect | Good | Bad | Miss
JudgeInner { diffs, combo, max_combo, counts:[u32;4], num_of_notes,
             early_kind, late_kind }
```
计分（judge.rs:215-235）——**与现版本不同，必须改**：
- `accuracy = (perfect + 0.65×good) / total`
- `score = round((0.9×accuracy + 0.1×max_combo/total) × 1e6)`，全 Perfect 直接 1e6
- `real_time_accuracy` 用已判定数作分母

Flick 判定用 `FlickTracker`：按指尖速度阈值 `FLICK_SPEED_THRESHOLD × dpi/386` 判定滑动方向。
Hold 判定是分段状态机：按住期间按 `HOLD_PARTICLE_INTERVAL=0.15` 周期发粒子，
松开/超时按 `UP_TOLERANCE` 判 perfect/good。

### 1.4 时间（`time.rs`）

`TimeManager`：web 端用 `performance.now()`（**不是** AudioContext.currentTime，
源码注释明确说 currentTime 不稳定、延迟严重）；native 用 `Instant::now()`。
`now() = (pause_time ?? real_time - start_time) × speed`；
`update(music_time)` 做音画微调：`start_time -= (music_time - now()) × force(3e-3)`。

### 1.5 音符渲染状态（`core/note.rs:175-192, 220-234`）

```
now_transform: rotation × nonuniform_scale × translation
  - tr.x *= incline_val × ctrl_obj.pos      (非 Hold)
  - incline_val = 1 - incline_sin × (base×aspect + translation.y) × RPE_HEIGHT/2/360
  - scale.y = 1 若 note_uniform_scale 关闭
height = note.height / aspect × spd ;  line_height = line_height / aspect × spd
base = height - line_height               // 决定音符在判定线上方的位置
```
BadNote：暗红 `(0.4235,0.2627,0.2627)`，`BAD_TIME=0.5` 渐隐（我之前加的渐隐方向对）。

---

## 2. 模块映射（Rust → MoonBit）

| phira 源文件 | MoonBit 目标 | 内容 | 一比一程度 |
|---|---|---|---|
| `core/tween.rs` | `port/tween.mbt` | 33 个缓动函数 | ✅ 完全 |
| `core/anim.rs` | `port/anim.mbt` | Anim<T>/Keyframe/插值/next 链 | ✅ 完全 |
| `core/object.rs` | `port/object.mbt` | Object/CtrlObject 变换 | ✅ 完全 |
| `time.rs` | `port/time.mbt` | TimeManager（宿主注入时钟） | ✅ 逻辑完全 |
| `judge.rs` | `port/judge.mbt` | JudgeStatus/Judgement/判定窗口/计分 | ✅ 判定核心完全（`Hold` 五字段对齐上游） |
| `judge.rs` | `port/session.mbt` | Judge::update 主循环（游标/hold/自动 miss/pre-judge/commit/触摸多点） | ✅ 键盘路径与触摸路径均完全（`spd` 缩放、指针位置参与 hold 与 pre-judge） |
| `judge.rs` | `port/flick.mbt` | FlickTracker（手势阈值/方向/停止态） | ✅ 完全（含 275 dpi 硬编码这一上游行为） |
| `core/note.rs` | `port/note.mbt` | NoteKind/Note/now_transform/渲染状态 | ✅ 数据结构与状态计算完全；贴图绘制归宿主 |
| `core/line.rs` | `port/line.mbt` | JudgeLine/fetch_pos/fetch_rot | ✅ 状态计算完全 |
| `core/chart.rs` | `port/chart.mbt` | Chart/order/attach_ui | ✅ 完全 |
| `parse/rpe.rs` | `port/rpe.mbt` | RPE JSON 解析（事件→Anim） | ⚠️ 解析完整；贴图/音频资源加载归宿主 |
| `core/render.rs` | —（不移植） | GL 渲染、顶点缓冲、粒子 buffer | ❌ MoonBit 无 GL 绑定 |
| `scene/game.rs` | —（不移植） | 场景/输入/UI 编排 | ❌ 归宿主 JS |
| `particle.rs` | `port/particle.mbt` | 4 方形粒子参数计算 | ✅ 参数完全；绘制归宿主 |

**边界原则**：MoonBit 负责所有"状态计算"（解析、动画插值、变换矩阵、判定、计分、
特效参数）；宿主 JS 只负责把状态画到 Canvas/WebGL 和处理 raw 输入。凡是不涉及
图形 API 和平台 IO 的逻辑，全部一比一翻译。

---

## 3. 渲染状态输出协议（MoonBit → JS）

MoonBit 每帧导出一个纯数据快照（经 JSON 边界，全部基本类型）：

```
Frame {
  time: Double,
  lines: [ { pos:[Double,Double], rot:Double, scale:[Double,Double],
             color:[Double,Double,Double,Double],
             notes: [ { x:Double, y:Double, rot:Double, scale:[Double,Double],
                        kind:Int, alpha:Double, hold_end_y:Double } ] } ],
  score: Int, combo: Int, accuracy: Double,
  fx: [ { x:Double, y:Double, kind:Int, color:[Double,...] } ]
}
```

JS 侧 `app.js` 只做：拿到 Frame → Canvas 画判定线/音符/特效。
判定、计分、动画全部由 MoonBit 内核算——这是和现在版本最大的区别
（现在是 JS 自己算音符位置，内核只算判定/计分）。

---

## 4. 分阶段实施

- **Phase 0 许可改造**：moon.mod / LICENSE / THIRD_PARTY / README / 申报口径 → GPL-3.0 ✅
- **Phase 1 纯逻辑一比一**：tween → anim → object → time → judge(计分口径改对) + 全量单元测试 ✅
- **Phase 2 数据结构一比一**：note / line / chart / JudgeStatus（`Hold` 五字段） ✅
- **Phase 3 RPE 解析**：把 RPE JSON 的事件流翻译成 Anim 关键帧（事件→TweenId 映射） ✅
- **Phase 4 渲染状态导出 + 判定循环**：frame 快照 + `Judge::update` 键盘路径 + JS 消费层 ✅
- **Phase 5 Mooncakes 重发**：0.2.0 GPL-3.0，README 补移植声明 ⏳ 待办

---

## 5. 诚实边界（MoonBit 做不到的）

1. **GL/贴图渲染**：MoonBit 无 macroquad/GL 绑定，顶点缓冲、着色器、图集逐帧
   动画无法在 MoonBit 内实现，归宿主 JS。这不是"简化"，是平台能力边界。
2. **音频播放**：sasa 音频、Flick 音效采样归宿主 Web Audio。
3. **一比一的定义**：本文的"一比一"指**逻辑与状态计算逐函数翻译**，
   不是像素级复刻整个客户端（那是 macroquad 游戏，不是 MoonBit 项目）。
4. **工作量**：核心约 3000+ 行 Rust 需翻译，是数天的工程量，不是一次对话能完成；
   建议按 Phase 逐步验收。

---

## 6. 与用户确认

- [x] 接受 GPL-3.0 许可改造（含已发布 0.1.0 的处理方式）
- [x] 接受"一比一 = 逻辑状态逐函数翻译、渲染归 JS"的边界定义
- [x] 确认按 Phase 0→5 逐步实施，还是优先某几个 Phase
