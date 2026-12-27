# 问玄管理台和问玄寺院 · macOS

在 Xcode 打开 [AskXuanAdmin.xcodeproj](AskXuanAdmin.xcodeproj)，选择对应的共享 Scheme。两个应用可同时安装、登录及运行，最低支持 macOS 14。工程和 iOS 共用站点校验、深链解析及菜单读取逻辑。

| 应用 | Scheme | Bundle ID | 网页入口 | 深链示例 |
| --- | --- | --- | --- | --- |
| 问玄管理台 | AskXuanAdmin | com.askxuan.admin.mac | `/admin/`，包含商城和十方运营 | `askxuan-admin://open/admin/commerce/orders` |
| 问玄寺院 | AskXuanTemple | com.askxuan.temple.mac | `/temple/`，包含入驻和本寺业务 | `askxuan-temple://open/temple/bookings` |

沿用平台版原有的应用标识和 WebKit 存储。寺院版具有独立沙盒，首次安装需要重新登录。旧 `/shop/*` 书签仍由平台的网页兼容页接管。深链只指定本应用的站内路径，登录、权限及未授权页面的去向由网页和服务端决定。

## 操作

业务内容由在线后台通过 WebKit 加载。网页发布后，重新加载即可使用更新的页面。窗口、系统菜单、快捷键、滚动与返回手势、文件操作由 macOS 承接。首次使用和刷新需要网络。更改网页的浅深色或简繁体偏好时，应用同步调整窗口和菜单。支持系统减少动态效果、降低透明度及带玻璃材质的新版工具栏。

| 快捷键 | 操作 |
| --- | --- |
| ⌘K | 聚焦网页主导航搜索，保留岗位权限和搜索别名 |
| ⌘F | 在当前页查找文字，用上下箭头按钮选择上一处或下一处 |
| ⌘[、⌘] | 沿历史记录后退、前进 |
| ⌘R、⇧⌘H | 重新载入、返回本应用首页 |
| ⌘+、⌘-、⌘0 | 放大、缩小、实际大小 |
| ⌘P | 打印当前页，也可在系统面板保存为 PDF |

登录后可在系统菜单栏的「管理台 → 主导航」访问当前岗位可见的入口。窗口较窄时，网页可能只显示导航分组。可用 ⌘K 展开搜索。文字输入和弹窗操作期间，主导航菜单会跟着网页收起。

上传使用系统文件选择器，导出和备份下载使用保存面板。图片在独立临时视图预览，公开的商品或手串设计通过用户站点预览。工具栏「更多 → 在浏览器中打开」只传递当前后台路径，浏览器需要独立登录，请在打开后重新选择筛选条件。

## 生成和打包

在本目录执行以下命令。只在改动工程定义或增删源码后执行第一行。

```sh
xcodegen generate
bash build.sh "$(mktemp -d /private/tmp/askxuan-mac-release.XXXXXXXX)"
```

脚本为两个目标分别生成兼容 Apple 芯片和 Intel 的 .app 及 ZIP，核对签名、架构和图标。使用本机 ad-hoc 签名，外部分发还需 Developer ID 签名和公证。验收包统一按工作区规则归档。

`ASKXUAN_WEB_BASE_URL` 和 `ASKXUAN_CUSTOMER_BASE_URL` 是写入 Info.plist 的构建设置，分别是管理站与公开商品预览站的 HTTPS 源站。切换环境时同步配置两项，保留系统证书验证。Debug 运行可设置 `ASKXUAN_MAC_TEST_ORIGIN`，仅接受 localhost 或 127.0.0.1。Release 忽略该变量。

## 验证

两套测试分别由各自的应用托管。普通单元测试校验身份配置、路径隔离、公开预览、语言与缩放。集成测试使用无持久化 WebKit 存储及合成账号，检测真实网页构建的登录页、偏好、菜单、页面切换及返回。先在两个网页项目构建 dist，再在独立终端运行以下本地服务。

```sh
node ../../packages/apple-portal/Tests/fixture-server.mjs
```

在本目录运行两套测试。省略本地源站参数时只运行单元测试。

```sh
for target in AskXuanAdmin AskXuanTemple; do
  xcodebuild -project AskXuanAdmin.xcodeproj -scheme "$target" \
    -destination 'platform=macOS' -configuration Debug \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
    ASKXUAN_MAC_TEST_ORIGIN=http://127.0.0.1:18764 test
done
```

测试只核对受控环境中的页面和交互。真实账号审批、签名下载、资金操作、实际打印及分发需要单独验收。
