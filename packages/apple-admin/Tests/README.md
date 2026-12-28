# 原生后台核对

以下命令在前端仓库根执行。权限检查使用当前网页的角色声明及原生过滤逻辑。

```sh
node packages/apple-admin/Identity/sync-directory.mjs --check
out=$(mktemp -d)
swiftc packages/localization/native/AppLanguage.swift \
  packages/apple-admin/Identity/Admin{Directory.generated,Access,Session}.swift \
  packages/apple-admin/Tests/AdminIdentityChecks.swift -o "$out/access"
"$out/access"
```

在专用模拟器或 Mac 测试环境执行时，可对 Debug 额外传入 `OTHER_SWIFT_FLAGS=$(inherited) -DNATIVE_ADMIN_CHECK -j2`。此模式默认使用本地 URLProtocol 响应认证、权限与示例数据，逐个切换岗位可见主项、子页和参数页。默认不连接业务服务。iOS 日志与截图写入该模拟器应用的 tmp，Mac 写入系统临时目录，文件名均以 `native-platform-` 或 `native-temple-` 开头。只在专用测试副本中启用，不要分发这类构建。正常 Debug 与 Release 均不包含测试身份。

记录中的 MOUNT 只表明 SwiftUI 的目标视图触发了加载。表单写入、实时音视频、订单金额、真机推送和外部服务均需要各自的验收。出现 MISS、DENIED 或 UNMAPPED 时，核对菜单、岗位授权和页面映射。

## 回环网关联调

仅在一次性联调库、专用账号和本机测试网关中使用。网络路径不接受任意主机。应用不会在 Release 版读取测试配置。

- 以上述 Debug 检查条件构建，启动时设置 `ASKXUAN_LOCAL_ACCEPTANCE=1`，会改用 `127.0.0.1:28080` 的实际网关。十方与 API 同源代理位于 `127.0.0.1:28522` 时，另设 `ASKXUAN_LOCAL_GARDEN=1`。账号名须以 apple 起始，使用新的临时凭据及服务端登记的一次性验证码。将 `ASKXUAN_INTEGRATION_LOGIN` 指向当前应用能读取的专用登录请求 JSON，包含 account、password、captchaId、captchaCode。不得使用正式凭据。该文件只放在测试沙箱，结束后移除。每轮需要新的验证码。
- 原生应用会登录、按岗位逐项加载页面并退出。附加的 http.txt 只记录当前导航、请求方法、路径、HTTP 状态码及业务码。页面并发请求可能在下一页完成，HTTP 文件用来检查总体错误及服务覆盖，不能独立作为每个页面写入成功的证据。
- `Tests/PlatformIntegration.swift` 与 `Tests/KnowledgeIntegration.swift` 作为独立命令行目标链接 macOS Debug 的 AskXuanAdmin 模块与调试动态库，从标准输入读取同样格式的新验证码及专用账号。平台检查默认只读，`--exercise-local-data` 才会在本机执行分类、调价、资料审核、寺院推荐、心愿关联和打款沙箱操作。知识库用例在单独的临时引擎创建合成资料并核实审核前、启用后、撤销后的可见性。不可连接现有知识库实例。
- `Tests/TempleIntegration.swift` 对已登录本地 T001 的原生会话执行寺院服务、档案和排班写入与回读。个人端的隔离宿主说明见 [iOS 工程](../../../apps/ios/README.md)。

## 业务逻辑与词表

在前端仓根运行以下离线回归。试答测试仅使用合成的 HTTP 响应。服务时段与机构分类测试只在内存中生成请求体。

```bash
(
  set -e
  out=$(mktemp -d)
  cd packages/apple-admin
  common=(../localization/native/AppLanguage.swift Identity/Admin{Directory.generated,Access,Session}.swift Workspace/{AdminDisplay,ResourceCatalog}.swift)
  swiftc "${common[@]}" Workspace/AgentDraft.swift Tests/AgentChecks.swift -o "$out/agent"
  "$out/agent"
  swiftc "${common[@]}" Workspace/{ServicePlan,ProviderDirectory}.swift Tests/DirectoryChecks.swift -o "$out/directory"
  "$out/directory"
)
```

六个目标共用主词表和原生补充词表。编辑界面后在 Mac 安装本仓 `packages/localization` 的锁定开发依赖，执行 `npm run generate:native`，检查 `native/Native-zh-Hant.json` 的变更。生成过程使用本机 SwiftSyntax 提取源代码文本，不修改独立网页仓的词表。

## 管理端流程回归

在前端仓根用 Bash 执行以下命令。离线测试从当前目录提取业务类型，直接复用原生的规则、字段和操作代码，不启动应用或接触账号。

~~~bash
set -e
out=$(mktemp -d)
cd packages/apple-admin
awk '/^struct ProductCategories:/{hide=1} /^struct BraceletSnapshot /{hide=0} /^struct BraceletModeration:/{hide=1} !hide' Workspace/ManagementCatalog.swift > "$out/Catalog.swift"
awk '/^struct OperationsEditor:/{exit} 1' Workspace/OperationsEditor.swift > "$out/Fields.swift"
awk 'BEGIN{print "import Foundation"} /^enum AdminRoutes /{printing=1} printing' Workspace/AdminApp.swift > "$out/Routes.swift"
awk '/^struct BoardReport:/{exit} 1' Workspace/BoardReport.swift > "$out/Analytics.swift"
swiftc -parse-as-library ../localization/native/AppLanguage.swift Identity/Admin{Directory.generated,Access,Session}.swift \
    Workspace/{AdminDisplay,ResourceCatalog,TempleContracts,PlatformRules,OperationCatalog}.swift \
    "$out"/{Catalog,Fields,Routes,Analytics}.swift Tests/ManagementFlowChecks.swift -o "$out/check"
"$out/check"
~~~

ManagementFlowIntegration.swift 是独立的本地联调命令行程序，链接 macOS 的 Debug AskXuanAdmin 模块和调试动态库，不加入应用目标。只接受单独创建的 applemgmtplatform 和 applemgmttemple 测试账号及本机回环网关，每次调用从标准输入读取一份新生成的登录证明。不要将登录响应、验证码或账号文件加入源码、日志或交付包。

- 平台的 platform 参数检查快递公司、模板、地区、敏感词、优惠券、财务和模拟打款。reconcile 后跟已履约并评价的专用全院预约单号，验证模拟支付按订单号和支付单号查询以及只读权限。
- 寺院的 gallery 后跟合成图片文件名，可测试上传和删除。fulfill 后跟专用全院预约单号与图片文件名，验证确认、开始、沟通、进度与回执。在合成客户请求补充后重跑 fulfill，客户确认并评价后使用 reply 和同一订单号验回复。仅使用测试订单，上传和发布会在测试库保留履约历史。
- application 后跟专用寺院、独立法师两份已提交的申请编号，平台读取证明、通过申请并回读。profile 在寺院建立测试档案，master-audit 与 assign 分别在平台审核和寺院分配该测试法师。邮箱激活及恢复后的登录验证独立进行。
- more 使用独立的只读岗位、测试账号和测试营销活动。ai-preview 只在本机纯模拟模型下使用，预览草稿和评测不保存配置。classic-preview 使用单独监听回环 28580 的经典模式网关。wallet 后跟专用全院模拟支付并已评价的预约号，校验模拟提现和重复提交。returns 依次传入本轮模拟商城订单编号、售后编号和测试标记，核验回环服务的模拟支付记录后再审核和退款。审批提交与异步退款到账分开核查。
- 上述用例写入一次性服务数据并切换测试账号状态。结束后按本地联调环境约定销毁专属实例，不要连接共享数据库或线上服务。

## 交付包检查

运行 `python3 packages/apple-admin/Tests/check-bundles.py 交付目录/iOS/*.zip 交付目录/macOS/*.zip`，将「交付目录」替换为实际路径。脚本核对六个标识、六包签名、Mac 双架构、iOS 模拟器架构及钥匙串所属的应用标识、源码和应用直接链接的框架，检查应用内有无 HTML、JavaScript 或 WebAssembly 资源，校验 DIY 原生素材署名元数据。此项检查不需要启动应用或提供账号。
