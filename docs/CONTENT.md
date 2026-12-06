# 内容清单 / Content inventory

这份文档是用来**做减法**的。每一项都写清楚：它是什么、代码在哪、砍掉要动几个地方、砍掉之后玩家会少什么。

> 改完代码记得回来改这份表，不然它很快就会骗人。

图例：**成本** = 维护它的长期负担（美术、文案、平衡、测试）。
**砍除难度** = 删掉它要动多少地方。

---

## 1. 导航与模式

| 功能 | 代码位置 | 状态 | 成本 | 砍除难度 | 砍掉的影响 |
|---|---|---|---|---|---|
| 主菜单（标题 + 三个按钮 + 最高分） | `Views/MainMenuView.swift` | 可用 | 低 | — | 入口，不建议砍 |
| 菜单背景蜂巢插画 | `MainMenuView.HexagonBackdrop` | 可用 | 低 | 极易（删一个 View） | 菜单变纯色，省一点启动绘制 |
| 无尽模式 | `LevelCatalog.endless` | 可用 | 低 | 易 | **这是核心循环**，砍了等于没游戏 |
| 关卡模式 | `LevelSelectView` + `LevelCatalog.builtIn` | 可用 | **高** | 中（删 1 个 View + 1 个按钮 + 解锁逻辑） | 失去单人进度感；但省掉最大的一块设计工作量 |
| 设置页 | `Views/SettingsView.swift` | 可用 | 低 | 易 | 玩家无法关音效 / 重置进度 |
| 暂停覆盖层 | `Views/Overlays.swift` | 可用 | 低 | — | 必需 |
| 结算覆盖层（通关 / 失败） | `Views/Overlays.swift` | 可用 | 低 | — | 必需 |

---

## 2. 关卡系统

目前有 **6 个内置关卡 + 1 个无尽模式**。定义在 `Core/LevelCatalog.swift`。

| 关卡 | 目标 | 调色板 | 出块形状 | 特殊设定 | 主题色 |
|---|---|---|---|---|---|
| L01 初筑蜂房 | 得 400 分 | 2 色 | drift, pair | 速度 ×0.7 | hive 琥珀 / 暖黑 |
| L02 双色花粉 | 消除 45 格 | 3 色 | + pulse | 速度 ×0.8 | meadow 青柠 / 森林绿 |
| L03 守住蜂巢 | 坚持 90 秒 | 3 色 | + fan, cascade | 速度 ×0.9 | bloom 霓虹粉 / 梅紫 |
| L04 破壁而出 | 得 1600 分 | 4 色 | + bloom | 预置 3 格，要先挖开 | violet 电光紫 / 靛蓝 |
| L05 争分夺秒 | 180 秒内得 2600 分 | 4 色 | 全部 | 只有 5 行容错 | ember 朱红 / 焦红棕 |
| L06 夜班采蜜 | 得 5000 分 | 4 色 | 全部 | 开局即 25% 难度 | night 冰蓝 / 午夜蓝 |

**5 种目标类型**（`Core/LevelDefinition.swift` 的 `LevelObjective`）：

| 类型 | 说明 | 建议 |
|---|---|---|
| `.endless` | 撑到蜂巢满 | 保留 |
| `.reachScore(n)` | 达到分数 | 保留，最通用 |
| `.clearCells(n)` | 消除 n 格 | 和 reachScore 体感重复度高，**可砍** |
| `.survive(seconds:)` | 坚持 n 秒 | 保留，节奏和前两种不一样 |
| `.scoreWithinTime(score:seconds:)` | 限时达分 | 保留，适合做后期关卡 |

砍一种目标类型要动三处：`LevelObjective` 的 case、`GameEngine.checkObjective()`、`objectiveProgress`，再给五份 `Localizable.strings` 加文案。

---

## 3. 出块形状（最值得考虑砍的地方）

定义在 `Core/Swarm.swift` 的 `Shape`。每个形状都要单独调平衡、单独验证手感。

| 形状 | 行为 | 节奏 | 成本 | 建议 |
|---|---|---|---|---|
| `drift` | 单格随机面 | 基准 | 低 | **必留**，是所有节奏的底色 |
| `pair` | 对面两格同色 | ×1.05 | 低 | 保留，逼玩家二选一 |
| `fan` | 相邻三面，中间异色 | ×1.25 | 中 | 保留，最有策略味 |
| `cascade` | 绕圈走，中途折返 | ×0.45 | 中 | 保留，制造压力峰值 |
| `bloom` | 六面齐发，3 种预设排布 | ×1.9 | **高** | 好看但最难平衡，**首选可砍** |
| `pulse` | 同一面连下两格 | ×0.5 | 低 | 保留，给玩家送连锁机会 |

砍一个形状**不用改代码**：从关卡的 `allowedShapes` 里去掉即可。彻底删掉才需要动 `Shape` 枚举和对应的 `emit` 方法。

---

## 4. 游戏内系统

| 功能 | 代码位置 | 状态 | 成本 | 建议 |
|---|---|---|---|---|
| 连锁 / Chain 倍率 | `GameEngine.advanceChain()` | 可用 | 中 | 保留，是分数上限的来源 |
| 连锁计时环（绕中枢） | `CombRenderer.drawChainTimer` | 可用 | 低 | 保留 |
| 空蜂室轮廓提示 | `CombRenderer.drawEmptyChambers` | 可用 | 低 | 保留，可读性关键 |
| 落地撞击位移 | `Comb.addNudge` | 可用 | 低 | 保留，手感 |
| 飘字（+分数 / 连锁） | `Core/FloatingText.swift` | 可用 | 低 | 可砍，纯装饰 |
| 难度爬升 intensity | `Swarm.advanceIntensity` | 可用 | 中 | 保留，核心难度曲线 |
| 预置方块 | `LevelDefinition.seededCells` | 可用 | 低 | 保留，关卡设计的好工具 |
| 固定随机种子 | `LevelDefinition.seed` | 可用 | 低 | 保留，可做"每日挑战" |
| 主题系统（6 套：hive 琥珀 / meadow 青柠 / bloom 霓虹粉 / violet 电光紫 / ember 朱红 / night 冰蓝） | `Rendering/Theme.swift` | 可用 | 低 | 每关一套皮肤，相邻关卡在色环上隔开；关卡列表每张卡穿自己关卡的颜色 |

---

## 5. 系统服务

| 功能 | 代码位置 | 状态 | 说明 |
|---|---|---|---|
| 音效 + 音乐 | `Services/AudioManager.swift` + `Rhythm/` | 可用，**全部代码合成** | 启动时离线合成，不带任何音频素材。详见 5.1 |
| 素材覆盖 | 同上 | 可选 | 往 bundle 的 `Sounds/` 放同名文件（`tap` `turn` `land` `clear` `chain` `stab` `whoosh` `lapse` `levelCleared` `overflow` `ui` `enter` `back` `tick` `stamp` `best` `music`）就替换掉对应的合成音；替换音立即播放，不对齐节拍网格。想用自己购买授权的商用音效库（比如 BBC 音效的商用授权版）就走这条路，注意 BBC Sound Effects 网站上的免费版只允许个人、教育和研究用途 |
| 触感反馈 | `Services/HapticsManager.swift` | 可用 | 不需要素材，已经有手感 |
| 进度存档 | `Services/ProgressStore.swift` | 可用 | UserDefaults，存最高分 + 每关最佳 + 已通关列表 |
| 关卡解锁 | `ProgressStore.isUnlocked` | 可用 | 线性解锁，通一关开一关 |
| 多语言（英 / 简中 / 繁中 / 日 / 韩） | `Resources/*.lproj` + `Core/Localization.swift` + `Services/LanguageSettings.swift` | 可用 | 默认跟随系统（包括系统设置里给本应用单独选的语言），也能在设置页固定成某一种，切换即时生效不用重启。主屏幕图标下的名字按系统语言显示：Honeycomb / 蜂巢消消乐 / 蜂巢消消樂 / ハニカム / 허니콤 |

### 5.1 音频系统（玩家也是乐手）

124 BPM，C 大调王道进行（Fmaj7–G7–Em7–Am7），8 小节循环（约 15.5 秒），立体声，16 分音符带 swing。所有声音都在 `Rhythm/SoundDesign.swift` 里用代码合成，用 `tools/render-audio.sh` 可以导出成 WAV 直接听。

核心思路来自成功的音游/音乐游戏（Lumines、Tetris Effect、Rez 一类）：**玩家触发的每个音都编进音乐里**。点击时立刻响一个干脆的木鱼声保证手感，同时在音乐的下一个 16 分音符上弹出一个当前和弦里的音；消除时立刻响冲击声，和弦 stab 落在网格上。所以怎么点都像踩在拍子上。

| 内容 | 怎么响 | 代码位置 | 砍掉难度 |
|---|---|---|---|
| 音乐·核心层 | 底鼓 + 切分合成贝斯（共振滤波）+ FM 电钢琴反拍 + 柔和 pad，被底鼓侧链压缩，混响 | `SoundDesign.renderCore` | 低：音量设 0 即可 |
| 音乐·律动层 | 808 金属踩镲（开/闭、带力度浮动）+ 沙锤 + 2、4 拍拍手 + 第 8 小节军鼓过门 + 循环开头的镲 | `renderDrive` | 低 |
| 音乐·闪光层 | 8 小节五声音阶主旋律（FM pluck + 附点乒乓延迟）+ 后半段拨弦琶音 | `renderSparkle` | 低 |
| 层的混音 | 菜单静音 / 游戏随强度推进 / 暂停压低并低通 / 结算交给结算音 | `AudioManager.layerTargets(for:)`、`musicCutoff(for:)` | 低 |
| 点击 | 木鱼声立即响；音符取当前和弦的音阶梯，左点往上走、右点往下走，量化到下一个 16 分音符；左右声像 | `Effect.tap`、`Effect.turn(note:)`、`SoundDesign.turnNote` | 低 |
| 消除 / 得分 | 立即：清脆起音 + 低频冲击 + 拍手声（连击高时加镲），按位置左右声像；网格上：新闻片头式得分音——当前和弦的铜管 stab + 从左到右的钟琴琶音 + 低音根音，立体声大厅混响，每级连击铜管升一个转位、钟琴多一个音（最多 6 级）；≥5 块加一声镲 | `Effect.clear(chain:)`、`Effect.stab(chain:chord:)` | 低 |
| 过关 | 音乐在下一拍切掉，IV–V–I 铜管 + 定音鼓 + 镲 + 上行钟琴 | `Effect.levelCleared`、`AudioManager.endRun` | 低 |
| 失败 | 和弦降调掉电声，音乐同时"磁带停转"（变速 1→0.25 并淡出） | `Effect.fail`、`AudioManager.endRun` | 低 |
| 开始一局 | 拔刀声：梳状滤波扫频的刮擦 + 钢的泛音 + 低频 | `Effect.enter` | 低 |
| 按钮 | 新闻报时 pip 式：清脆开关声 + 左右微失谐的 C6 正弦 pip + 低频木质感 + 小板式混响；返回键是同一个 pip 下行四度 | `Effect.ui`、`Effect.back` | 低 |
| 结算 | 印章：反向镲 + 上扫噪声蓄力 0.22 秒后砸下（定音鼓 + 铜管弦乐和弦 + 拍手；通关大三和弦带镲和钟琴，失败低沉小三和弦）；分数滚动是逐级升高的 pip；新纪录是钟琴分解和弦 + 铜管 | `Effect.stamp(cleared:)`、`.tick(rung:)`、`.best` | 低 |
| 节拍时钟 | 画面每一帧都读同一个时钟，动效和音乐对齐；每局从第 1 小节开始 | `Rhythm/BeatClock.swift`，`AudioManager.beatPosition(at:)` | 高：画面动效和音符量化全靠它 |

行为：`ambient` 模式，不会打断用户自己在放的音乐；别的 App 在放歌时自动静音背景音乐只留音效；切后台暂停，回来重新开始。

### 5.2 画面动效

全部在 `Rendering/Effects.swift`（状态）+ `Rendering/CombRenderer.swift`（绘制）。都是 Canvas 直接画，不用图片。

| 动效 | 何时出现 | 跟节拍 | 砍掉难度 |
|---|---|---|---|
| 点按：半边泛光 + 六边形波纹 + 蜂巢轻微回弹 | 每次点左/右 | 声音同一帧 | 低 |
| 节拍环 + 彗星播放头 | 一直在，每小节转一圈 | 是 | 低 |
| 腔室波纹 | 每拍从中心往外扫一次 | 是 | 低 |
| 中心心跳 | 每拍一跳，重拍更亮 | 是 | 低 |
| 声呐环 | 每小节一圈 | 是 | 低 |
| 背景光点（34 个） | 一直在缓慢漂 | 重拍时一闪 | 低 |
| 消除：粒子 + 冲击环 + 火花 + 闪屏 | 消除时，连击越高越猛 | — | 低 |
| 落地火花 | 块落定 | — | 低 |
| 危险：外框红色脉冲 + 暗角 | 最高的一列接近顶部 | 半拍一闪 | 低 |
| 失败：颜色抽干 | 游戏结束 | — | 低 |
| 分数跳动 / 标题呼吸 | 分数变化 / 主菜单 | 标题跟节拍 | 低 |
| 主菜单演示盘 | 主菜单背景，每小节转一次 | 是 | 低：删 `AttractBoard` |

性能：粒子上限 420，按颜色×透明度批量画；模拟器 Debug 包实测稳定 60 fps，**真机还没测**。

---

## 6. 还没做的（想清楚再加）

| 功能 | 说明 |
|---|---|
| 色盲模式 | 目前只靠颜色区分格子。可以给每种颜色加一个小图形 |
| 教程 / 新手引导 | 现在直接开局，没有任何教学 |
| 断点续玩 | 退到后台再回来会从暂停继续，但杀进程后进度丢失 |
| 排行榜 / Game Center | 无 |
| 内购 / 广告 | 无 |
| iPad 专属布局 | 能跑，但只是把棋盘放大居中 |
| 横屏 | iPhone 锁竖屏，iPad 四向 |
| 每日挑战 | `seed` 已经支持了，缺的只是一个入口 |

---

## 7. 建议的最小可发布集

如果目标是"先做出一个能发、能自己玩下去的版本"，我建议这样砍：

**保留**
- 无尽模式 + 关卡模式（砍到 3 关）
- 目标类型只留 `.endless` / `.reachScore` / `.survive`
- 出块形状只留 `drift` `pair` `fan` `pulse`
- 连锁、难度曲线、触感、进度存档、设置页
- 1 套主题（comb），暗色主题留着以后做

**砍掉或推迟**
- `bloom`（最难平衡）和 `cascade`（可以放到后期关卡再开）
- `.clearCells` 和 `.scoreWithinTime` 两种目标
- 飘字（或者只留 +分数，去掉连锁飘字）
- 菜单背景插画（换成纯色 + 一个 logo）

这样砍下来，要做的美术只有：**App 图标 + 4 种格子颜色 + 1 套 UI 配色**；要做的音效只有 **4 个**（`land` `clear` `turn` `overflow`）；要设计的关卡只有 **3 关**。

真正不能省的只有一件事：**App 图标**，没有它连装到手机上都难看。

---

## 8. 怎么改

### 加一关
往 `Core/LevelCatalog.swift` 的 `builtIn` 里追加一个 `LevelDefinition`，再去五份 `Localizable.strings` 各加一行关卡名。

### 不想改代码就调关卡
往 bundle 里放一个 `Levels.json`，内容是 `LevelDefinition` 数组。有这个文件时它会完全覆盖 `builtIn`。

### 调手感
全部数值在 `Core/Balance.swift`，每个字段都有注释。关卡可以覆盖其中的 `rows`，其余是全局的。

### 换配色
往 `Rendering/Theme.swift` 的 `Theme.all` 加一套，然后把关卡的 `themeName` 指过去。`CellColor` 是身份不是颜色，所以改配色碰不到规则和测试。

### 加一种语言
把 `Resources/en.lproj` 复制成新语言的文件夹，翻译里面的 `Localizable.strings`（游戏文案）和 `InfoPlist.strings`（图标下的名字）；在 `Core/Localization.swift` 的 `AppLanguage` 加一个 case 和它的自称，放进 `pinned` 让设置页列出来；再把语言代码加到工程的 `knownRegions`。本地化测试会检查每种语言的键是否齐全、格式占位符是否一致。

### 调声音
音色、音量、节奏型都在 `Rhythm/SoundDesign.swift`；BPM 改 `SoundDesign.bpm`（画面动效会自动跟着变）。改完运行 `tools/render-audio.sh`，在 `build/audio-preview/` 听 WAV，`demo-run.wav` 是一段按游戏逻辑（点击量化到网格、过关切音乐）模拟的对局，`demo-fail.wav` 是失败时的磁带停转。

### 调动效
强度、颜色、数量在 `Rendering/Effects.swift`（`tap`、`handle`、`particleLimit`），怎么画在 `Rendering/CombRenderer.swift`，配色在 `Rendering/Theme.swift`。
