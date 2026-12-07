# App Store 截图 / App Store screenshots

模拟器原生分辨率直出，未缩放、未加边框。状态栏统一覆盖为 09:41、满格信号、100% 电量。

| 目录 | 设备 | 尺寸 | App Store Connect 槽位 |
| --- | --- | --- | --- |
| `iphone-6.9/` | iPhone 17 Pro Max | 1320 × 2868 | iPhone 6.9"（必填） |
| `ipad-13/` | iPad Pro 13-inch (M5) | 2064 × 2752 | iPad 13"（保留 iPad 支持时必填） |

每个目录各 10 张，中英文两套：

1. `01-menu` 主菜单
2. `02-levels` 关卡列表
3. `03-play` 对局中
4. `04-clear` 通关结算（iPhone 英文为 `04-pause` 暂停页）
5. `05-settings` 设置

重截方法见 [`docs/RELEASE.md`](../docs/RELEASE.md)：用 `xcrun simctl io <udid> screenshot` 直出即可。
