# 问玄管理台和问玄寺院 · 原生 Mac 应用

在 Xcode 27 打开 [AskXuanAdmin.xcodeproj](AskXuanAdmin.xcodeproj)。最低 macOS 14，支持 Apple 芯片与 Intel 两种架构。业务页面由 SwiftUI、AppKit、Charts 和 SceneKit 原生绘制。两款应用分别登录并使用各自的钥匙串会话。

| 角色 | Scheme | 应用标识 | 深链示例 |
| --- | --- | --- | --- |
| 平台和商城 | AskXuanAdmin | `com.askxuan.admin.mac` | `askxuan-admin://open/admin/commerce/orders` |
| 寺院 | AskXuanTemple | `com.askxuan.temple.mac` | `askxuan-temple://open/temple/bookings` |

主窗口按岗位显示分组侧栏。使用 ⌘K 查找功能、⌘R 刷新、⇧⌘H 返回首页，或从系统「管理台」菜单直达当前账号可见的入口。列表支持筛选和查看详情。上传、图片和附件通过系统文件面板操作。当前页可导出为 CSV。外观和语言从账号菜单切换。平台版沿用此前管理台应用的标识，升级后原网页会话不会作为原生登录凭据使用。

## 构建

在本目录执行以下命令。只在工程定义或源文件清单变化后执行第一行。

```sh
xcodegen generate
bash build.sh "$(mktemp -d /private/tmp/askxuan-mac.XXXXXXXX)"
```

脚本按两个目标生成通用版应用和 ZIP，检查签名、应用图标及 CPU 架构。本机 ad-hoc 签名用于本地测试，正式外部分发还需要 Developer ID 与 Apple 公证。

`ASKXUAN_API_ORIGIN` 是编译时写入 Info.plist 的 HTTPS API 源站。默认连接家服，前台操作按服务端权限执行。见[共享业务代码](../../packages/apple-admin/Workspace)、[测试说明](../../packages/apple-admin/Tests/README.md)及 [iOS 配置](../ios/README.md)。
