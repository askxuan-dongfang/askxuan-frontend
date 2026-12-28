# 问玄东方 · 用户端 iOS

在 Xcode 打开 [DongFangApp.xcworkspace](DongFangApp.xcworkspace)。用户端使用 SwiftUI、UIKit、SceneKit 和原生网络请求，应用标识为 `com.dongfang.customer`，最低支持 iOS 17。应用内的业务页面、造像与命盘均由原生视图绘制。用户主动选择真实银行卡支付后，系统打开支付服务商的托管收银台。返回应用后重新向服务端核对订单。

## 打开与构建

日常使用已生成的工作区。没有 Pods 时在此目录运行 `pod install`，保留现有锁定版本。Swift Package Manager 会按工程设置解析 WebRTC 159.0.0。新增源码或资源后，先执行 `xcodegen generate`，再执行 `pod install` 并复核工程差异。

```sh
xcodebuild -workspace DongFangApp.xcworkspace \
  -scheme DongFangApp -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$(mktemp -d /private/tmp/askxuan-customer.XXXXXXXX)" \
  CODE_SIGNING_ALLOWED=NO build
```

应用从 Info.plist 的 `ASKXUAN_API_BASE_URL`、`OPENIM_API_URL`、`OPENIM_WS_URL` 读取服务地址。主 API 自带 `/api/v1`。调试环境使用本机测试服务时，再启用定向预览。真实设备需要签名、可达的联调服务和对应的推送环境。

## 可选的 Google 登录

使用同一个项目下为本应用标识注册的 iOS 客户端。在构建设置中将公开的 iOS 客户端 ID 写入 `ASKXUAN_GOOGLE_IOS_CLIENT_ID`，将反向客户端标识写入 `ASKXUAN_GOOGLE_CALLBACK_SCHEME`。认证服务同时配置 `AUTH_GOOGLE_WEB_CLIENT_ID` 和 `AUTH_GOOGLE_IOS_CLIENT_ID`。配置未匹配时不显示入口。用户明确选择 Google 后，系统浏览器完成授权，回到 App 后通过一次性校验值兑换结果。关联与解除需要验证问玄注册邮箱。

## 用户页面

- 「我的 → 外观与语言」可以跟随系统、选择简体中文、繁体中文或 English。在前端仓根运行 `python3 apps/ios-customer/scripts/sync-language.py` 合并 H5 词表及原生界面专用译文。英文资源位于 `DongFangApp/Resources/en.json`，业务数据保留服务端原文。
- 首页的「在线祈福」进入问玄·十方。可切换地区与殿堂、旋转和缩放造像，进入原生庭院点选地面行走、选择八位香客、切换全景、进入各殿观像，使用抽签、静修、同游、许愿与还愿、活动报名、共修、家人称呼、语音与文字回应。随喜供养由服务器定价，先创建订单，再明确确认支付。
- 「在线祈福 → 轻量阅读」使用同一份殿堂目录。可选地区与殿堂、查看文字介绍、展开诵读内容，并继续静修、许愿、查看祈愿回应和供奉记录。此模式不创建造像或庭院，也不加入同游。切换回「3D 观像」时保留当前殿堂。下次进入沿用上次手动选择。也可从「寺院服务 → 轻量阅读」直达，或使用应用链接 `askxuan-customer://open/yunxiu/reading`。
- 「问玄 → 命盘」读取五组公开示例。登录后按服务器提供的技能和字段起盘，支持小六壬北京时间与手填农历、六爻逐次投币等方式。可从问事及已解锁报告保存原盘，查找、删除、对照命盘，携带一张或两张盘提问。
- AI 支持查看及维护个人记忆、问答次数、追问对比已解锁报告、反馈和记录后续。户型图可用底图逐点标注及校准比例。报告中推荐的师傅、寺院、服务、商品、手串与专题使用原生页面。预约和 DIY 在确认时重新核对时间、库存或价格。
- 「东方珠作」沿用原生 3D 编辑器和重力模拟。手串按吊扣宽度计入绳长，邻近挂件共享空隙。库存葫芦与平安扣使用独立车削曲面和金属扣，保留商家配置的自定义模型。构建仅拷贝原生编辑器用到的 JSON、图片与 HDR。素材署名在应用内的原生来源页和包内 `DiyMaterials/sources.json` 保留。
- 「我的 → 收支记录」分开显示真实和模拟记录，可重新查询银行卡支付、关闭待付单及查看关联订单。支付状态只采信服务端，应用不会按回跳参数将订单标成已支付。创作收益单独展示。
- 「我的 → 消息」可进入公告、管理通知、查看业务消息和处理未读状态。

## 十方资源与联调

[十方原生资源](../../packages/shifang-native/)中的房间目录与压缩网格取自 [web-garden](../web-garden/) 的同一套发布资源，含七个地区、八个虚拟场地和二十二份殿堂网格及八种香客造型。安装十方站点依赖后，在本目录运行 `node Tests/sync-shifang.mjs` 重新生成。另用 `node Tests/sync-shifang-studies.mjs --check` 核对 32 件仅供鉴赏的史册作品。命盘合成示例与独立 H5 的 `src/components/ai/examples/plates.json` 对应。

进入十方时优先读取 `/yunxiu/park/directory.json` 的已发布目录。服务未升级或请求失败时，显示随应用提供的目录并标明状态。服务器公告维护时不展示殿堂。账号操作走 `/yunxiu/api`，同游使用短期入场凭证连接 `/yunxiu/park/garden`。语音需麦克风授权和可用的听写服务。

## 验证边界

在 Xcode 的 DongFangAppTests 中运行 `AppleParityTests`、`AiReportParityTests`、`DiyGeometryTests`、`H5ParityTests`。模型解码与界面检查、真实服务联调、真机支付与通知验收分别记录。十方庭院使用共享坐标、造像及香客模型。原生庭院提供装束、试穿、动作预览和同游坐席，每殿最多陈列 16 件代表性供奉，列表显示对应记录。建筑与材质有简化。连续语音需要本人开启，停止或离页后关闭。设备录音、同游和订单变更后的同步需在目标环境验收。

## 用户端契约回归

在本目录运行以下独立测试，覆盖目录类型隔离、每批 50 项、英文说明审核、师傅演示标记、预约取消状态、相对媒体地址及十方链接。不需要登录，不发送网络请求。

~~~sh
out=$(mktemp -d /private/tmp/askxuan-customer-regression.XXXXXXXX)
swiftc -swift-version 5 -module-cache-path "$out/modules" \
  DongFangApp/App/Configuration.swift DongFangApp/Models/Booking.swift \
  DongFangApp/Models/Master.swift DongFangApp/Models/CustomerCatalog.swift \
  Tests/CustomerParityRegression.swift -o "$out/check"
"$out/check"
MASTER_RATINGS_TEST_OUTPUT_DIR="$out/ratings" scripts/test-master-ratings.sh
~~~

- 选择 English 后，目录标题、说明和交易准入从已发布译文取得。未审核、缺少版本或具名商品规格会阻止对应英文交易。商城、积分兑换和活动参与随单提交确认版本，服务端报告版本变化时需重新核对。已下单商品、积分兑换及活动记录优先展示当时的说明。师傅直约、购买咨询和定制手串按网页规则限制英文新购。
- 预约指定师傅前查询咨询资格，已有咨询可继续。全寺执行不要求选人。服务订单的详情可进入沟通记录、确认回执、补付、取消及查看评价。状态与费用按服务端结果显示。
- “在线祈福”支持应用链接 `askxuan-customer://open/yunxiu`、`askxuan-customer://open/yunxiu/reading` 和 `askxuan-customer://open/c/quiet`。可带 `site` 与 `hall` 选取目录中的场地和殿堂，带 `light` 则以轻量模式打开。

### 一次性隔离环境

`Tests/CustomerIntegration.swift` 仅供独立 Debug 测试宿主使用。它使用业务 APIClient、AuthStore、JourneyAPI、购物车和解码模型，会将合成账号的登录状态写入该测试宿主。请使用一次性测试沙箱与已设为模拟收银的本机数据库，不能连接生产环境。

把文件加入独立测试目标。测试进程环境中的 `ASKXUAN_JOURNEY_API_URL` 设为 `http://127.0.0.1:28080/api/v1`，`ASKXUAN_INTEGRATION_LOGIN` 指向沙箱内的合成用户登录响应 data JSON。通过 `let evidence = try await CustomerIntegration.run()` 取回逐项结果。检查每条 FAIL 和 SKIP，不将空列表计作有内容的操作验收。

测试会尝试创建及回读临时地址、命盘、手记、收藏、关注和购物车并恢复。模拟订单与售后记录保留在一次性隔离库中。付款仅接受本机返回的单一 mock 渠道，测试不会唤起外部收银或退出共享会话。正式设备、真实账单、物流、直播、推送和远端模型需另外核验。

手串专项检查需在同一隔离账号先创建模拟支付并通过审核的可发布定稿。在独立宿主设置 `ASKXUAN_LOCAL_PUBLISHED_DESIGN` 为该测试作品编号会改跑七项检查，读取个人列表、核对材料、修改五行和寓意、组合检索并恢复原标签。此操作写入本机测试数据并更新版本。页面宿主对 `/c/diy/:id` 可传纯数字查看公开快照，或传 `mine:编号` 查看本人作品。`/c/diy/editor` 接受本人作品编号或 `try-on`，分别测试继续编辑和按手围试戴。
