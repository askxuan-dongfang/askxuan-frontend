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

在专用模拟器或 Mac 测试环境执行时，可对 Debug 额外传入 `OTHER_SWIFT_FLAGS=$(inherited) -DNATIVE_ADMIN_CHECK -j2`。这个编译条件使用本地 URLProtocol 响应认证、权限与示例数据，逐个切换岗位可见主项、子页和参数页。测试版不连接业务服务器。iOS 日志与截图写入该模拟器应用的 tmp，Mac 写入系统临时目录，文件名均以 `native-platform-` 或 `native-temple-` 开头。只在专用测试副本中启用，不要分发这类构建。正常 Debug 与 Release 均不包含测试身份。

记录中的 MOUNT 只表明 SwiftUI 的目标视图触发了加载。表单写入、实时音视频、订单金额、真机推送和外部服务均需要各自的验收。出现 MISS、DENIED 或 UNMAPPED 时，核对菜单、岗位授权和页面映射。

## 交付包检查

运行 `python3 packages/apple-admin/Tests/check-bundles.py 交付目录/iOS/*.zip 交付目录/macOS/*.zip`，将「交付目录」替换为实际路径。脚本核对六个标识、Mac 双架构与签名、iOS 模拟器架构、源码和应用直接链接的框架，检查应用内有无 HTML、JavaScript 或 WebAssembly 资源，校验 DIY 原生素材署名元数据。此项检查不需要启动应用或提供账号。
