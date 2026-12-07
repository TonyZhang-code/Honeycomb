# App Store Connect 提交指引

一份可以照着从头点到底的清单，外加五种语言写好的商店文案。
技术侧的配置（Bundle ID、签名、图标、隐私清单、导出合规）见
[`RELEASE.md`](RELEASE.md)；这份只管**要在网页上填什么**。

- 截图：[`../screenshots/`](../screenshots)，iPhone 6.9" 和 iPad 13" 各 10 张
- 隐私政策 URL：`https://tonyzhang-code.github.io/Honeycomb/docs/privacy.html`
- 技术支持 URL：`https://tonyzhang-code.github.io/Honeycomb/docs/support.html`

---

## 一、逐步流程

### 第 1 步 · 建 App 记录

App Store Connect ▸ 我的 App ▸ **+** ▸ 新建 App

| 字段 | 填 |
|---|---|
| 平台 | iOS |
| 名称 | `Honeycomb Beat` — 光秃秃的 `Honeycomb` 已被占用，ASC 存不下去 |
| 主要语言 | English (U.S.) |
| 套装 ID | `com.tonyzhang.honeycomb` |
| SKU | `HONEYCOMB001`（任意，不公开） |
| 用户访问权限 | 完全访问权限 |

> 套装 ID 下拉框里没有它，说明还没归档过——先按 `RELEASE.md`
> 做一次 **Product ▸ Archive**，Xcode 会自动去开发者后台注册 App ID。

### 第 2 步 · 上传构建版本

Xcode Organizer ▸ Distribute App ▸ App Store Connect ▸ Upload。
上传完要等 5–30 分钟处理，构建版本才会出现在网页上。

> **主要语言是所有未本地化地区的兜底。** 这里是 English (U.S.)，所以
> 德、法、巴西这些没单独做本地化的店面显示英文那一套。简中 / 繁中 /
> 日文 / 韩文都要另外添加本地化。
>
> 主要语言建完还能在「App 信息 ▸ 综合信息 ▸ 主要语言」里改，但只能
> 选**已经添加过本地化**的语言，而且那个语言的截图必须是单独上传的、
> 不是从别的语言复制过来的。
>
> **不要靠删掉 App 记录重来。** 只要 App Store 见过这个套装 ID，它就
> 基本回收不了，删完 `com.tonyzhang.honeycomb` 就废了。

### 第 3 步 · App 信息（全局，只填一次）

| 字段 | 填 |
|---|---|
| 类别 | 主要：**游戏**，子类 **休闲游戏 + 音乐游戏**；次要：**娱乐** |
| 内容版权 | 留空（原创，不含第三方素材） |
| 年龄分级 | 见下方第 6 步 |

### 第 4 步 · 本地化文案

先把 English (U.S.)（主要语言）填完，再用「产品页面信息」右上角那个
语言下拉 ▸ 添加语言，依次加上 **简体中文 / 繁体中文 / 日文 / 韩文**，
逐语言粘贴下面第二节的文案。

名称在全 App Store 范围内唯一。某个语言的名称存不下去就在后面缀一个
词（`蜂巢消消乐：节拍版`），**不要为此去改套装 ID**。

**截图**在「App 预览和截屏」页签：iPhone 6.9" 和 iPad 13" 两组，图在
[`../screenshots/`](../screenshots)。中文两种用 `*-zh.png`，其余语言用
`*-en.png`。

**标题素材**在「标题和搜索结果」页签，选填，每种语言各一张。
[`../store-assets/`](../store-assets) 里两个尺寸、两个版本都有，由
`swift tools/hero.swift <folder>` 画出来：

| 文件 | 用途 |
|---|---|
| `hero-5244x2950.png` / `hero-3840x1646.png` | 带 HONEY COMB BEAT 字标，默认用这个 |
| `hero-plain-*.png` | 纯画面不带字 |

字标放在画面左侧、靠近中线，棋盘让到右边——和主菜单的排法一样，
底下一排是四种格子颜色。

图上只有字标和色块，**没有需要翻译的句子**（标语在副标题字段里已经
有了），所以五种语言传同一个文件就行。

App Store 会把自己的 App 名字压在这张图上，并按版位裁成不同比例。真
遇到压字打架或者字标被裁掉，换成 `hero-plain-*` 那版。
每种语言各自上传截图——同一套图可以重复用，但建议中文版用 `*-zh.png`、
其余语言用 `*-en.png`。

### 第 5 步 · App 隐私

数据收集 ▸ **"我不收集此 App 中的数据"**。
这个游戏不联网、不埋点、不含第三方 SDK，整份问卷就这一个答案。
隐私政策 URL 填上面那条。

### 第 6 步 · 年龄分级问卷

所有暴力 / 性暗示 / 恐怖 / 赌博 / 药物 / 医疗 / 竞赛类问题一律选
**无**；下面这几个也都是否：

- App 内购买项目：**否**
- 广告：**否**
- 不受限制的网页访问：**否**
- 用户生成内容、聊天、社交功能：**否**

结果应为 **4+**。

### 第 7 步 · 定价与销售范围

- 价格：**免费**（或你想要的档位）
- 销售范围：全部国家和地区
- 没有 App 内购买项目要配

### 第 8 步 · 版本发布信息

| 字段 | 填 |
|---|---|
| 版本号 | `1.0.0` — 苹果默认填的是 `1.0`，改掉；必须和工程里的 `MARKETING_VERSION` 一字不差 |
| 构建版本 | 选第 2 步上传的那个 |
| 版权 | `2026 Cheng Zhang` |
| 发布方式 | 手动发布（审核通过后你自己点上架） |
| 审核备注 | 见下 |

**审核备注（粘到 Notes 里）：**

```
The game is fully offline. It makes no network requests, collects no
data, contains no ads and no in-app purchases. No sign-in is required,
so no demo account is needed.

All six campaign stages are unlocked in sequence; stage 1 can be
cleared in about a minute. Endless mode is available from the main
menu without any unlock.

All audio is synthesised in code at launch — the bundle ships no audio
assets and no third-party material.
```

联系人填你自己的姓名、邮箱和电话（审核页上的，不会公开）。

### 第 8.5 步 · 中国大陆的两项合规（只有在中国大陆上架才需要）

版本页顶部那两条蓝色提示是 2026 年新加的，走 **App 合规** 那一栏：

| 项目 | 要什么 |
|---|---|
| 安全评估 | 在全国互联网安全管理服务平台做完安全评估，把**通过记录**和**报告副本**传上来 |
| AIGC 服务声明 | 声明 App 是否提供人工智能生成/合成内容服务，并填备案信息 |

这个游戏没有任何 AIGC 功能（音乐是代码合成的 DSP，不是生成式模型），
AIGC 声明填「否」即可。安全评估则需要有效的 ICP 备案主体，个人开发者
办下来比较费时间。

**两条路，先选一条再提交：**

- 想上中国大陆 → 先把这两项办完，否则提交会被卡。
- 暂时不上 → 第 7 步「价格与销售范围」里**取消勾选中国大陆**，这两条
  提示就不再拦你，其余国家/地区照常审核。以后办好了再加回来。

### 第 9 步 · 提交

右上角 **"提交以供审核"**。导出合规会被 Info.plist 里的
`ITSAppUsesNonExemptEncryption = NO` 自动回答，不会再弹问卷。

---

## 二、商店文案

> 括号里是 App Store Connect 的字数上限。

### English (U.S.) — 主要语言

**Name**（30）
```
Honeycomb Beat
```

**Subtitle**（30）
```
Turn the comb. Match three.
```

**Promotional Text**（170，可随时改，不走审核）
```
Six stages, six palettes, one endless run. Every tap lands on the beat — the music is built out of how you play.
```

**Keywords**（100，逗号分隔不留空格）
```
hexagon,match 3,puzzle,rhythm,music,arcade,offline,combo,hex,block,falling,casual,chain,beat
```

**Description**（4000）
```
Cells fall onto a six-sided comb. Turn the comb, line up three of a colour, clear them before the hive fills. That is the whole game — and then the music starts answering you.

PLAYED ON THE BEAT
Every tap fires a note from the chord that is currently playing, quantised to the next sixteenth. Clearing a run drops a brass stab on the grid. The longer your chain, the higher the horns climb. You do not play along to the soundtrack; the soundtrack is assembled out of what you do.

SIX STAGES, SIX LOOKS
Each stage brings its own palette, its own falling shapes and its own way to fail. Build the hive at an easy drift, survive ninety seconds under pressure, dig out a seeded board, or chase 2600 points against a clock. Clear one to open the next.

ENDLESS
No objective, no ceiling. The pace climbs until the comb overflows. Your best score is kept for the next run.

MADE SMALL ON PURPOSE
No network. No accounts. No ads. No in-app purchases. Nothing is collected about you — the game has nothing to send and nowhere to send it. Every sound is synthesised in code when the app launches, so the download stays tiny.

Five languages: English, 简体中文, 繁體中文, 日本語, 한국어. Plays on iPhone and iPad.
```

**What's New in This Version**（4000）
```
First release.
```

---

### 简体中文

**名称**（30）— 和设备主屏图标下的名字一致
```
蜂巢消消乐
```

**副标题**（30）
```
转动蜂巢，三连消除
```

**宣传文本**（170）
```
六个关卡，六套配色，一局无尽。每次点击都踩在拍子上——这首曲子是你自己弹出来的。
```

**关键词**（100）
```
六边形,消消乐,三消,益智,音乐,节奏,休闲,方块,连击,单机,无广告,解压,蜂巢,拼图
```

**描述**（4000）
```
方块落进一个六边形的蜂巢。转动蜂巢，凑够三个同色消掉，别让它堆满。规则就这么多——然后音乐开始回应你。

每一次点击都在拍子上
你点的每一下，都会从当前和弦里取一个音，对齐到下一个十六分音符弹出来。消除时落下一记铜管重音。连击越长，铜管升得越高。你不是跟着配乐玩，这首曲子本身就是你弹出来的。

六个关卡，六种面孔
每一关有自己的配色、自己的出块方式、自己的失败方法。从最慢的节奏开始筑巢，在压力下撑满九十秒，挖开预置的死格，或者和时钟抢两千六百分。通一关，开一关。

无尽模式
没有目标，没有上限。节奏一路爬升，直到蜂巢溢出。最高分会留给下一局。

刻意做得很小
不联网，不要账号，没有广告，没有内购。关于你的一切都不收集——这个游戏既没有东西可发，也没有地方可发。所有声音都在启动时用代码现场合成，所以安装包很小。

支持英文、简体中文、繁体中文、日文、韩文。iPhone 和 iPad 都能玩。
```

**本版本新增内容**
```
首个版本。
```

---

### 繁體中文

**名稱**（30）
```
蜂巢消消樂
```

**副標題**（30）
```
轉動蜂巢，三連消除
```

**宣傳文字**（170）
```
六個關卡，六套配色，一局無盡。每次點擊都踩在拍子上——這首曲子是你自己彈出來的。
```

**關鍵字**（100）
```
六邊形,消消樂,三消,益智,音樂,節奏,休閒,方塊,連擊,單機,無廣告,解壓,蜂巢,拼圖
```

**描述**（4000）
```
方塊落進一個六邊形的蜂巢。轉動蜂巢，湊足三個同色消掉，別讓它堆滿。規則就這麼多——然後音樂開始回應你。

每一次點擊都在拍子上
你點的每一下，都會從當前和弦裡取一個音，對齊到下一個十六分音符彈出來。消除時落下一記銅管重音。連擊越長，銅管升得越高。你不是跟著配樂玩，這首曲子本身就是你彈出來的。

六個關卡，六種面貌
每一關有自己的配色、自己的出塊方式、自己的失敗方法。從最慢的節奏開始築巢，在壓力下撐滿九十秒，挖開預置的死格，或者和時鐘搶兩千六百分。通一關，開一關。

無盡模式
沒有目標，沒有上限。節奏一路爬升，直到蜂巢溢出。最高分會留給下一局。

刻意做得很小
不連網，不要帳號，沒有廣告，沒有內購。關於你的一切都不收集——這個遊戲既沒有東西可發，也沒有地方可發。所有聲音都在啟動時用程式碼即時合成，所以安裝檔很小。

支援英文、簡體中文、繁體中文、日文、韓文。iPhone 和 iPad 都能玩。
```

**此版本新增內容**
```
首個版本。
```

---

### 日本語

**名前**（30）
```
ハニカム
```

**サブタイトル**（30）
```
巣を回して、3つそろえる
```

**プロモーション用テキスト**（170）
```
6つのステージ、6つの色、そして終わりのない1戦。タップはすべて拍の上に乗る——この曲は、あなたの手で組み立てられます。
```

**キーワード**（100）
```
六角形,パズル,音ゲー,リズム,音楽,落ちゲー,カジュアル,暇つぶし,コンボ,オフライン,広告なし,ハニカム
```

**説明**（4000）
```
六角形の巣にブロックが落ちてきます。巣を回して同じ色を3つそろえて消す。巣が埋まる前に。ルールはこれだけ——そこから音楽が応え始めます。

タップはすべて拍の上に
タップするたび、いま鳴っているコードから音がひとつ選ばれ、次の16分音符にそろえて鳴ります。消すとグリッドの上にブラスのスタブが落ちる。チェーンが伸びるほどブラスは高く登っていく。曲に合わせて遊ぶのではなく、曲のほうがあなたの手つきから組み上がります。

6ステージ、6つの表情
ステージごとに配色も、落ちてくる形も、負け方も違います。ゆるやかなテンポで巣を組む回、90秒を耐え抜く回、埋まった盤面を掘り返す回、時計と2600点を争う回。ひとつクリアすると次が開きます。

エンドレス
目標なし、上限なし。巣があふれるまでテンポは上がり続けます。ベストスコアは次の一戦まで残ります。

あえて小さく
通信なし、アカウントなし、広告なし、App内課金なし。あなたに関するデータは一切集めません——送るものも、送り先もないからです。すべての音は起動時にコードで合成しているので、ダウンロードはごく軽量です。

対応言語：英語、簡体字中国語、繁体字中国語、日本語、韓国語。iPhoneとiPadで遊べます。
```

**このバージョンの新機能**
```
初回リリース。
```

---

### 한국어

**이름**（30）
```
허니콤
```

**부제**（30）
```
벌집을 돌려 세 개를 맞추세요
```

**프로모션 텍스트**（170）
```
여섯 스테이지, 여섯 가지 색, 그리고 끝없는 한 판. 모든 탭이 박자 위에 떨어집니다 — 이 곡은 당신이 직접 연주해 만든 것입니다.
```

**키워드**（100）
```
육각형,퍼즐,리듬,음악,캐주얼,콤보,오프라인,광고없음,벌집,블록,매치3,아케이드
```

**설명**（4000）
```
육각형 벌집 위로 블록이 떨어집니다. 벌집을 돌려 같은 색 세 개를 맞춰 없애세요. 벌집이 가득 차기 전에. 규칙은 이게 전부입니다 — 그다음부터 음악이 대답하기 시작합니다.

모든 탭이 박자 위에
탭할 때마다 지금 울리는 코드에서 음 하나가 골라져, 다음 16분음표에 맞춰 울립니다. 블록을 없애면 그리드 위로 브라스 스탭이 떨어집니다. 연쇄가 길어질수록 브라스는 더 높이 올라갑니다. 배경음악에 맞춰 노는 게 아니라, 그 곡 자체가 당신의 플레이로 조립됩니다.

여섯 스테이지, 여섯 가지 얼굴
스테이지마다 색도, 떨어지는 모양도, 지는 방식도 다릅니다. 느긋한 속도로 벌집을 쌓고, 압박 속에서 90초를 버티고, 미리 막힌 판을 파내고, 시계와 2600점을 다툽니다. 하나를 깨면 다음이 열립니다.

무한 모드
목표도, 한계도 없습니다. 벌집이 넘칠 때까지 속도는 계속 올라갑니다. 최고 점수는 다음 판까지 남습니다.

일부러 작게 만들었습니다
네트워크 없음, 계정 없음, 광고 없음, 앱 내 구입 없음. 당신에 대한 어떤 데이터도 수집하지 않습니다 — 보낼 것도, 보낼 곳도 없으니까요. 모든 소리는 실행할 때 코드로 합성하므로 다운로드가 아주 가볍습니다.

지원 언어: 영어, 중국어 간체, 중국어 번체, 일본어, 한국어. iPhone과 iPad에서 모두 플레이할 수 있습니다.
```

**이번 버전의 새로운 기능**
```
첫 번째 릴리스.
```
