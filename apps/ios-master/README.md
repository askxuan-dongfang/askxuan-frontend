# 问玄大师 iOS

打开 `MasterApp.xcworkspace`。应用标识为 `com.askxuan.master`，面向 iOS 和 iPadOS 17 及以上设备。发布配置读取大师站点的 `/api/v1`、`/openim-api` 和 `/openim-ws`。系统栏使用当前 SDK 的原生样式，颜色随浅深外观切换。

## 构建

首次在本目录运行 `pod install`。OpenIM 使用 CocoaPods，原生音视频使用 Swift Package Manager 固定的 WebRTC 159.0.0，首次构建需要下载依赖。仅在修改文件列表或构建配置时先运行 `xcodegen generate`，然后重跑 `pod install`。

```sh
xcodebuild -workspace MasterApp.xcworkspace -scheme MasterApp \
  -configuration Release -sdk iphonesimulator -jobs 2 \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /private/tmp/askxuan-master CODE_SIGNING_ALLOWED=NO 'OTHER_SWIFT_FLAGS=$(inherited) -j2' build
```

真机需要签名、配置 Apple 推送和对应的设备权限。调试包使用 sandbox，发布包使用 production。推送可从通知页和设置中开关。聊天、来电由预约服务处理，站内消息和定向公告由消息服务处理。

## 使用

- 工作台汇总待确认及今日预约、待接开光任务、服务进度、内容与直播。独立执业和寺院纳管按账号资料显示对应入口。点击经营概览可进入收支记录或评价管理。
- 预约支持状态、日期、排班、接单执行和服务回执。消息区支持会话搜索、未读筛选、站内通知和公告。
- 咨询直接读取业务消息记录。文字、照片、语音、视频和文件使用同一账号的授权接口。附件上限为 20 MB。失败重试复用原消息编号。原生音视频入口依据服务端返回的通话能力显示，需启用 TURN 和麦克风、摄像头权限。
- 内容与直播支持添加、预览、前移和移除图文图片。首图是封面，预览读取失败仍保留原素材。视频可单独设置封面，MP4 和 MOV 上限为 32 MB。开播需要服务端开放直播能力并绑定 OpenIM 群组，绑定失败后可在同一房间继续。
- 我的包含头像、资料、专长、账号与安全、外观和语言。参考档位与服务定价分开维护，模拟提现只对服务端允许的已支付模拟结算显示。
- 日程按周一排在首列，可跨月、回到今天和撤销修改。切换日期、刷新或返回时会提示处理未保存的时段。取消所有勾选后，需另行确认设置休息日。已有预约仍需履约。
- 加持任务支持状态筛选，接单、拒绝、开始、完成均需确认。最多上传 9 份图片凭证。每张最多 8 MB，以媒体服务的实际限制为准。开光凭证与评价图片可在应用内查看、双击和双指缩放。
- 评价管理显示服务端按大师汇总的平均分和总数，支持星级筛选。未回复的预约评价可回复一次，最多 500 字。资料、专长、参考档位及服务价格在退出编辑时提示尚未保存的修改。
- 登录、入驻、激活与重置密码使用问玄工作账号。Google 关联属于信众账号，不能作为大师凭据使用。

## 本地验收

在前端仓根执行以下命令。前四组只使用合成数据，最后一项在本机 18417 端口提供内存中的演示数据，不向外转发。

```sh
bash apps/ios-customer/scripts/test-auth-expiry.sh
bash apps/ios-master/Tests/run-onboarding-regression.sh
bash apps/ios-master/Tests/run-master-workflows.sh
xcrun swiftc -swift-version 5 packages/chat-native/ChatNativeAPI.swift packages/chat-native/ChatThread.swift \
  apps/ios-master/Tests/NativeChatRegression.swift -o /private/tmp/askxuan-chat-regression
/private/tmp/askxuan-chat-regression
python3 apps/ios-master/Tests/native-chat-fixture.py
```

Debug 构建可通过 `ASKXUAN_JOURNEY_API_URL=http://127.0.0.1:18417/api/v1` 指定本机服务。仅在此时支持 `ASKXUAN_NATIVE_SCREEN` 直达 `chat`、`announcements`、`earnings`、`pricing`、`services`、`bookings`、`calendar`、`reviews`、`blessings`、`blessing`、`booking`、`content`、`history`、`messages` 和 `settings`。本机联调令牌使用单独的钥匙串服务。合成账号需配合工程已有的调试启动参数，勿使用真实凭据。模拟器构建或演示不代表系统推送、通话质量和真实业务已完成验收。


## 本机隔离联调

把 `Tests/MasterIntegration.swift` 作为独立 DEBUG 测试宿主的源码，宿主通过 `@testable import MasterApp` 使用应用的会话和网络层。测试启动前设置 `ASKXUAN_JOURNEY_API_URL=http://127.0.0.1:28080/api/v1`，再将 `ASKXUAN_INTEGRATION_LOGIN` 指向测试沙箱里仅含本机合成账号登录响应 data 的 JSON 文件。不得把该文件加入工程、源码或验收日志。

调用 `let checks = try await MasterIntegration.run()`。逐项检查返回的 PASS、FAIL 和 SKIP，空列表跳过的详情需补数据再测。测试会临时修改本机合成账号的参考定价，读回后恢复原值并再次核对。只对一次性隔离数据库运行，不使用线上账号。测试不发消息、不提交审核、不执行资金操作。

### 应用链接

使用 `askxuan-master://open/m/` 下的站内路径，可从工作台、履约、预约、咨询、内容、加持、日程、收支、评价、成长与设置等入口进入原生页面。预约、聊天、加持和履约记录支持详情编号。履约列表支持按状态、日期、搜索词及页码定位，详情的 `#receipts` 可定位至回执。未登录时等登录成功再打开，申请人保留在认证流程。记录归属由服务端会话检查。登录和申请页由认证状态控制，不通过工作台链接指派角色。

```sh
out=$(mktemp -d)
xcrun swiftc -swift-version 5 MasterApp/App/Configuration.swift Tests/MasterLinks.swift -o "$out/master-links"
"$out/master-links"
```
