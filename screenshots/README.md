# App Store 截图 / App Store screenshots

模拟器原生分辨率直出，未缩放、未加边框。状态栏统一覆盖为 09:41、满格信号、100% 电量。

| 目录 | 设备 | 尺寸 | App Store Connect 槽位 |
| --- | --- | --- | --- |
| `iphone-6.3/` | iPhone 17 Pro | 1206 × 2622 | **带灵动岛的 iPhone（中等显示屏）** — 现在的必填槽 |
| `ipad-13/` | iPad Pro 13-inch (M5) | 2064 × 2752 | iPad 13 英寸显示屏（保留 iPad 支持时必填） |
| `iphone-6.9/` | iPhone 17 Pro Max | 1320 × 2868 | 备用。这个尺寸**不被当前的 iPhone 槽接受**，上传会报「文件尺寸无效」 |

> 苹果把 iPhone 截图槽换成了按显示屏分级，不再按英寸列每一种机型。
> 中等显示屏槽接受 1179 × 2556 和 1206 × 2622（以及对应的横向尺寸）。
> `iphone-6.9/` 留着是因为「媒体管理」里可能还有别的槽用得上，平时别传它。

每个目录中英文两套：

1. `01-menu` 主菜单
2. `02-levels` 关卡列表
3. `03-play` 对局中
4. `04-clear` 通关结算（iPhone 英文是 `04-pause` 暂停页）
5. `05-settings` 设置

重截方法见 [`docs/RELEASE.md`](../docs/RELEASE.md)：装上模拟器构建，
`xcrun simctl status_bar <udid> override --time 09:41 …` 统一状态栏，
再用 `xcrun simctl io <udid> screenshot` 直出。
