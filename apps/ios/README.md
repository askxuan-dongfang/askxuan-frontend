# 问玄运营与寺院 · 原生 iOS

Xcode 27 打开 [AskXuan.xcodeproj](AskXuan.xcodeproj)。两个目标独立安装，支持 iOS / iPadOS 17 及以上。用户和大师各自使用单独的原生工程。

| 应用 | 目标 | 标识 | 工程 |
| --- | --- | --- | --- |
| 问玄东方 | DongFangApp | `com.dongfang.customer` | [用户工作区](../ios-customer/DongFangApp.xcworkspace) |
| 问玄大师 | MasterApp | `com.askxuan.master` | [大师工作区](../ios-master/MasterApp.xcworkspace) |
| 问玄管理台 | AskXuanAdmin | `com.askxuan.admin` | [管理工程](AskXuan.xcodeproj) |
| 问玄寺院 | AskXuanTemple | `com.askxuan.temple` | [管理工程](AskXuan.xcodeproj) |

## 交互

两个后台用 SwiftUI 的分栏导航、表单、系统搜索、图表、文件选择器及 SceneKit。iPhone 从页头返回菜单，iPad 与 Mac 可使用侧栏。按菜单名或别名查找功能。iOS 27 上账号菜单使用[固定在工具栏末端的系统位置](https://developer.apple.com/documentation/swiftui/toolbaritemplacement/topbarpinnedtrailing)。系统控件按系统版本提供玻璃或标准材质。账号菜单可以切换外观和语言、修改账号资料或退出。

管理角色的页面直接请求 API。菜单来自[权限模型](../../packages/apple-admin/Identity/AdminAccess.swift)，由当前认证服务返回的岗位、机构、权限和十方授权决定。未登录、审批中和无权限的账号使用独立界面。Keychain 按应用和环境区分会话。服务器仍然负责每项操作的最终授权。

用户和大师的聊天、页面、媒体、排盘及十方使用自己的原生实现。见[用户端说明](../ios-customer/README.md)、[大师端说明](../ios-master/README.md)。Mac 见[独立双后台](../macos-admin/README.md)。

## 构建

本目录的 `project.yml` 和 Mac 的 `project.yml` 各自管理两个后台目标，共用 [apple-admin](../../packages/apple-admin)、[本地化](../../packages/localization/native)、十方网格与材料模板。只要原生资源齐全，构建不需要网页产物或 H5 运行时。

在本目录执行以下命令。前两行只在品牌资源或工程源文件清单有变化时运行。

```sh
node sync-brand.mjs
xcodegen generate
out=$(mktemp -d)
bash build.sh iphonesimulator "$out/simulator"
bash build.sh iphoneos "$out/device"
```

模拟器目标使用 Xcode 的本地临时签名，以便为不同标识生成独立的模拟器钥匙串权限。用户端和大师端打模拟器包时同样使用 `CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=-`。真机 SDK 无签名构建用于编译检查。真机和分发需要对应的 Apple 描述文件、证书与设备，用户和大师端还需配置推送。默认 `ASKXUAN_API_ORIGIN` 指向家服的管理 API 源站。Debug 环境变量 `ASKXUAN_TEST_API` 只接受本机回环站点。切换部署时应先检查网关角色和返回字段。

## 日常核对

在仓根运行 `node packages/apple-admin/Identity/sync-directory.mjs --check`，检查角色和菜单变动。页面样式、操作和数据契约仍需逐项同步。独立 H5 与 TypeScript 依赖准备好后，`node packages/apple-admin/Tests/routes.mjs` 可以输出完整参考路由。管理端身份检查和合成界面验收方法见[测试说明](../../packages/apple-admin/Tests/README.md)。

## 原生页面检查宿主

`Tests/NativeScreensHost.swift` 只在独立 iOS 模拟器测试目标中编译，不在四个应用包中。用户检查链接 DongFangApp Debug 模块和 [CustomerScreens](../ios-customer/Tests/CustomerScreens.swift)。大师检查定义 `ROLE_MASTER` 并链接 MasterApp Debug 模块和 [MasterScreens](../ios-master/Tests/MasterScreens.swift)。使用各自测试专用的 Bundle ID 和独立钥匙串。

测试服务仅限本机回环网关。设置 `ASKXUAN_JOURNEY_API_URL` 为 `http://127.0.0.1:28080/api/v1`，或在十方同源转发测试中使用端口 28521。在宿主沙箱的临时目录放入专用合成登录响应 data 对象 `check.login` 与 `plan.json`。后者的 routes、capture、samples 都是路径到字符串的字典。routes 给出要加载的模板，capture 选择抽查截图，samples 传入测试记录编号。检查文件 `mounted.txt` 按页输出。无数据时回退列表或父页的路径不能计作相应详情完验。结束后删除测试宿主和全部登录文件，保留去敏后的结果。

## 本机交互联调

在配套的后端仓按 `scripts/dev/native-flows/README.md` 启动独立网关与临时数据，导出本次进程输出的 `NATIVE_FLOW_LAB`。本机测试网关固定在 127.0.0.1 的 28080 端口。只使用本轮创建的合成账号和专用模拟器，不连接已登录的个人设备。

四个 iOS 工程使用正常 Debug 模拟器签名。平台与寺院目标构建时附加 `OTHER_SWIFT_FLAGS='$(inherited) -DNATIVE_ADMIN_CHECK'`。将要操作的 Debug 应用装入专用模拟器后，在前端仓根按需执行。可省略 `--open` 直接进入应用首页。后端位于同级目录时不需要传 `--backend`。

```sh
python3 apps/ios/Tests/start-interactive.py --udid "$UDID" customer --open /c/shop
python3 apps/ios/Tests/start-interactive.py --udid "$UDID" master --open /m/fulfillment
python3 apps/ios/Tests/start-interactive.py --udid "$UDID" platform --open /admin/commerce/categories
python3 apps/ios/Tests/start-interactive.py --udid "$UDID" temple --open /temple/bookings
```

[启动器](Tests/start-interactive.py)只传入临时文件路径。用户与大师读取本机认证服务生成的登录响应，两个后台走登录和授权接口。交互模式不执行自动巡页。请记录实际点击、服务反馈和另一端读回结果。停止本机服务前完成所有需要会话的操作，清理临时模拟器的测试副本。交付 Release 包不含该测试入口。

平台与寺院的 Mac 应用还可以用同一临时网关测试。Debug 下启用上面的编译参数，设置 `ASKXUAN_LOCAL_ACCEPTANCE=1` 和 `ASKXUAN_LOCAL_INTERACTIVE=1`，并按[管理端测试说明](../../packages/apple-admin/Tests/README.md)提供一次性登录文件。用于核对网络请求时可把 `ASKXUAN_FLOW_LOG` 指向专用临时文件。记录仅包含页面、HTTP 方法、路径和状态码。请在结束后移除登录文件。

### 订单图片

用户端、两款 iOS 后台和两款 Mac 后台共用 [Common.xcassets](Resources/Common.xcassets) 内的三张目录商品照片，文件名与独立 H5 的 `public/assets/product-*.jpg` 一致。目录照片更新后，按相同名称同步这三个图像集，再用下列命令比较原件。新增商品和上传图仍按服务端返回的地址显示。

```sh
for photo in ../web-h5/public/assets/product-*.jpg; do
    filename=$(basename "$photo")
    cmp "$photo" "Resources/Common.xcassets/${filename%.jpg}.imageset/$filename"
done
```
