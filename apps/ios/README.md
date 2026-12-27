# 问玄东方 · 四款 iOS 应用

用 Xcode 27 打开 [AskXuan.xcodeproj](AskXuan.xcodeproj)，选择要运行的 Scheme。支持 iPhone 和 iPad，最低 iOS 17。正式版本默认连接家服的 HTTPS 站点。

| 应用 | Scheme | Bundle ID | 入口与深链示例 |
| --- | --- | --- | --- |
| 问玄东方 | AskXuanCustomer | com.dongfang.customer | `/c/`、`/yunxiu/` · `askxuan-customer://open/c/diy/editor` |
| 问玄大师 | AskXuanMaster | com.askxuan.master | `/m/` · `askxuan-master://open/m/bookings` |
| 问玄管理台 | AskXuanAdmin | com.askxuan.admin | `/admin/`、旧商城 `/shop/` · `askxuan-admin://open/admin/commerce/orders` |
| 问玄寺院 | AskXuanTemple | com.askxuan.temple | `/temple/` · `askxuan-temple://open/temple/schedules` |

四个目标可以同时安装。用户和大师沿用此前的包标识，安装到同一设备会替换原来对应的版本。网页登录会话独立保存在各自应用内，旧版钥匙串会话不会自动转为网页登录。两个旧版 SwiftUI 工程和源码完整保留。Mac 客户端见[双后台工程](../macos-admin/README.md)。

## 页面和操作

SwiftUI 与 WebKit 共用一份[应用代码](../../packages/apple-portal)。在线站点负责业务页面、账号、角色、审批、价格及业务状态。部署网站更新后，重新加载即可使用新版本。应用启动、切换到未加载的页面和读写数据均需要网络。家服、云端和本地合成站点的数据独立。

- 用户和大师分别使用五项和四项系统标签栏。标签、当前选中项、语言和角标取自页面。切换时调用原页面链接，保留原有导航与草稿逻辑。详情、沉浸模式、键盘和宽屏布局遵循页面自身规则。网页结构发生变化时，原生标签栏未准备好会保留网页导航。
- 管理端登录后，可在底栏后退、前进和查找功能。展开分组和搜索使用网页实际提供的菜单。商城、客服、自定义岗位、申请人及寺院绑定仍按服务端授权处理。键盘可用 ⌘K 搜索菜单、⌘[ 后退、⌘] 前进。
- 长按个人端标签、双指长按页面，或点管理端「…」可打开页面工具。支持缩放、查找、打印和重新加载。用户端可分享公开目录及公开详情的干净链接。文件上传调起系统选择器，下载完成后可在系统分享面板存入「文件」。
- 十方等新窗口用独立面板呈现。收银跳转使用独立的临时视图，返回本应用时通过原有页面查询支付状态。付款真实结果以服务端订单为准。
- 控件采用系统外观和玻璃样式。iOS 27 使用[固定工具栏操作](https://developer.apple.com/documentation/swiftui/toolbaritemplacement/topbarpinnedtrailing)，旧系统使用可用的标准操作。跟随网页简繁体、用户端英语、浅深色偏好，尊重系统减少动态效果和降低透明度设置。
- 用户或大师登录后可在页面工具开启系统消息提醒。需要真机推送权限、匹配签名、消息服务与预约服务的 APNs 配置。未授权或推送不可用时，仍可查看应用内会话、站内信与公告。设备离线或会话已失效可能使服务端解绑延迟。

## 配置和构建

各目标通过 `ASKXUAN_WEB_BASE_URL` 使用独立的构建设置。客户站、大师站、管理站依次为 `ASKXUAN_CUSTOMER_BASE_URL`、`ASKXUAN_MASTER_BASE_URL`、`ASKXUAN_ADMIN_BASE_URL`，值为包含端口的 HTTPS 源站，不附页面路径。调试模式可通过 `ASKXUAN_IOS_TEST_ORIGIN` 使用本机回环站点及临时存储。Release 不读取该环境变量。

正常编译直接使用已提交的工程。增加源文件或修改工程设置后，在本目录执行 `xcodegen generate`。同步品牌图标时执行 `node sync-brand.mjs`，原件见[品牌母版](../../packages/brand/README.md)。当前四款应用不依赖旧工程的 Pods。

在本目录检查全部目标的 Release 构建和身份信息。

```sh
out=$(mktemp -d)
bash build.sh iphoneos "$out/device"
bash build.sh iphonesimulator "$out/simulator"
bash check-products.sh "$out/device" "$out/simulator"
```

以上为无开发签名的构建检查。真机安装需在 Xcode 中为各目标使用有对应设备、App ID 和权限的描述文件。两个个人端需要 Push Notifications 能力。外部分发另需相应证书和发布流程。

## 验收

1. 在前端仓根目录，确保独立 H5 仓库位于 `apps/web-h5`。在 `apps/web-h5`、`apps/web-platform-admin`、`apps/web-temple-admin`、`apps/web-garden` 分别执行 `npm ci` 和 `npm run build`。
2. 在仓根执行 `node packages/apple-portal/Tests/fixture-server.mjs`。另开终端执行 `bash packages/apple-portal/Tests/verify.sh "$(mktemp -d)"`。脚本读取实际路由定义，检查站点隔离、主导航、受限岗位、通知跳转及宽窄两种布局。测试使用 macOS 上的非持久 WebKit 会话和合成数据。
3. 在仓根执行 `node packages/apple-portal/Tests/fixture-server.mjs --signed-in`。它仅在回环端口 18766 提供合成登录状态，另一个 18764 端口仍可运行访客测试。在 Xcode 选择 iPhone 模拟器，依次对四个 Scheme 运行 Test，检查实际系统控件。
4. 无头模拟器可在本目录运行 `bash simulator-check.sh <模拟器UUID> "$(mktemp -d)"`，仅用于已启动的专用测试模拟器，会替换其中相同标识的应用。保持第 3 步的服务运行。脚本单独编译带 `PORTAL_CHECK` 的 Debug 测试版本，直接检查挂载的标签栏及其委托、权限菜单数据、页面跳转、系统面板与缩放。结果和截图在指定目录。此方法不模拟手指点击，不计入 XCUITest 通过数。正常构建不含测试代码。
5. 登录、推送、传感器、拍摄、音视频、订单和支付按设备与部署环境另行验收。页面可加载和模拟器编译不证明上述实机流程已成功。
