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

| 关卡 | 目标 | 调色板 | 出块形状 | 特殊设定 |
|---|---|---|---|---|
| L01 初筑蜂房 | 得 400 分 | 2 色 | drift, pair | 速度 ×0.7 |
| L02 双色花粉 | 消除 45 格 | 3 色 | + pulse | 速度 ×0.8 |
| L03 守住蜂巢 | 坚持 90 秒 | 3 色 | + fan, cascade | 速度 ×0.9 |
| L04 破壁而出 | 得 1600 分 | 4 色 | + bloom | 预置 3 格，要先挖开 |
| L05 争分夺秒 | 180 秒内得 2600 分 | 4 色 | 全部 | 只有 5 行容错 |
| L06 夜班采蜜 | 得 5000 分 | 4 色 | 全部 | 开局即 25% 难度，暗色主题 |

**5 种目标类型**（`Core/LevelDefinition.swift` 的 `LevelObjective`）：

| 类型 | 说明 | 建议 |
|---|---|---|
| `.endless` | 撑到蜂巢满 | 保留 |
| `.reachScore(n)` | 达到分数 | 保留，最通用 |
| `.clearCells(n)` | 消除 n 格 | 和 reachScore 体感重复度高，**可砍** |
| `.survive(seconds:)` | 坚持 n 秒 | 保留，节奏和前两种不一样 |
| `.scoreWithinTime(score:seconds:)` | 限时达分 | 保留，适合做后期关卡 |

砍一种目标类型要动三处：`LevelObjective` 的 case、`GameEngine.checkObjective()`、`objectiveProgress`，再加两份 `Localizable.strings` 的文案。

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
| 主题系统（2 套） | `Rendering/Theme.swift` | 可用 | 低 | 保留 |

---

## 5. 系统服务

| 功能 | 代码位置 | 状态 | 说明 |
|---|---|---|---|
| 音效 | `Services/AudioManager.swift` | **框架就绪，无素材** | 需要 6 个文件：`land` `clear` `chain` `turn` `levelCleared` `overflow`，放进 bundle 的 `Sounds/` 目录。没文件时静默，不会崩 |
| 背景音乐 | 同上 | **框架就绪，无素材** | 文件名 `music`，循环播放，音量 0.35 |
| 触感反馈 | `Services/HapticsManager.swift` | 可用 | 不需要素材，已经有手感 |
| 进度存档 | `Services/ProgressStore.swift` | 可用 | UserDefaults，存最高分 + 每关最佳 + 已通关列表 |
| 关卡解锁 | `ProgressStore.isUnlocked` | 可用 | 线性解锁，通一关开一关 |
| 中英双语 | `Resources/*.lproj` | 可用 | 加语言只要加一个 `.lproj` |

---

## 6. 还没做的（想清楚再加）

| 功能 | 说明 |
|---|---|
| App 图标 | `Assets.xcassets/AppIcon.appiconset` 是空的，上真机前必须补一张 1024×1024 |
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
往 `Core/LevelCatalog.swift` 的 `builtIn` 里追加一个 `LevelDefinition`，再去两份 `Localizable.strings` 加一行关卡名。

### 不想改代码就调关卡
往 bundle 里放一个 `Levels.json`，内容是 `LevelDefinition` 数组。有这个文件时它会完全覆盖 `builtIn`。

### 调手感
全部数值在 `Core/Balance.swift`，每个字段都有注释。关卡可以覆盖其中的 `rows`，其余是全局的。

### 换配色
往 `Rendering/Theme.swift` 的 `Theme.all` 加一套，然后把关卡的 `themeName` 指过去。`CellColor` 是身份不是颜色，所以改配色碰不到规则和测试。
