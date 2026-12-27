# 问玄大师 iOS

打开 `MasterApp.xcworkspace`。应用标识为 `com.askxuan.master`，面向 iOS 和 iPadOS 17 及以上设备。发布配置读取大师站点的 `/api/v1`、`/openim-api` 和 `/openim-ws`。系统栏使用当前 SDK 的原生样式，颜色随浅深外观切换。

## 构建

首次在本目录运行 `pod install`。OpenIM 使用 CocoaPods，原生音视频使用 Swift Package Manager 固定的 WebRTC 159.0.0，首次构建需要下载依赖。仅在修改文件列表或构建配置时先运行 `xcodegen generate`，然后重跑 `pod install`。

```sh
xcodebuild -workspace MasterApp.xcworkspace -scheme MasterApp \
  -configuration Release -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /private/tmp/askxuan-master CODE_SIGNING_ALLOWED=NO build
```

真机需要签名、配置 Apple 推送和对应的设备权限。调试包使用 sandbox，发布包使用 production。推送可从通知页和设置中开关。聊天、来电由预约服务处理，站内消息和定向公告由消息服务处理。

## 使用

- 工作台汇总待确认及今日预约、待接开光任务、服务进度、内容与直播。独立执业和寺院纳管按账号资料显示对应入口。
- 预约支持状态、日期、排班、接单执行和服务回执。消息区支持会话搜索、未读筛选、站内通知和公告。
- 咨询直接读取业务消息记录。文字、照片、语音、视频和文件使用同一账号的授权接口。附件上限为 20 MB。失败重试复用原消息编号。原生音视频入口依据服务端返回的通话能力显示，需启用 TURN 和麦克风、摄像头权限。
- 我的包含头像、资料、专长、账号与安全、外观和语言。参考档位与服务定价分开维护，模拟提现只对服务端允许的已支付模拟结算显示。

## 本地验收

在前端仓根执行以下命令。前三组只使用合成数据，最后一项在本机 18417 端口提供内存中的演示数据，不向外转发。

```sh
bash apps/ios-customer/scripts/test-auth-expiry.sh
bash apps/ios-master/Tests/run-onboarding-regression.sh
xcrun swiftc -swift-version 5 packages/chat-native/ChatNativeAPI.swift packages/chat-native/ChatThread.swift \
  apps/ios-master/Tests/NativeChatRegression.swift -o /private/tmp/askxuan-chat-regression
/private/tmp/askxuan-chat-regression
python3 apps/ios-master/Tests/native-chat-fixture.py
```

Debug 构建可通过 `ASKXUAN_JOURNEY_API_URL=http://127.0.0.1:18417/api/v1` 指定本机服务。仅在此时支持 `ASKXUAN_NATIVE_SCREEN` 直达 `chat`、`announcements`、`earnings`、`pricing`、`services`。合成账号需配合工程已有的调试启动参数，勿使用真实凭据。模拟器构建或演示不代表系统推送、通话质量和真实业务已完成验收。
