# 问玄东方前端 0.0.1

本仓库维护四款 iOS、两款 macOS 应用、统一运营与寺院 Web 后台及共享视觉资源。`apps/web-h5` 位于本目录内，但属于独立 Git 仓库，须单独查看状态和提交。

## 当前入口

| 目录 | 当前用途 | 入口 |
| --- | --- | --- |
| [web-h5](apps/web-h5/README.md) | 信众与法师 H5 | `/c/*`、`/m/*`；独立仓库 `main` |
| [web-platform-admin](apps/web-platform-admin/README.md) | 统一运营后台，含商城业务与权限控制 | 部署 `/admin/`，商城 `/admin/commerce/*` |
| [web-temple-admin](apps/web-temple-admin/README.md) | 寺院机构后台 | 部署 `/temple/` |
| [ios](apps/ios/README.md) | 问玄管理台和问玄寺院 iOS | [AskXuan.xcodeproj](apps/ios/AskXuan.xcodeproj) |
| [macos-admin](apps/macos-admin/README.md) | 问玄管理台、问玄寺院 | [AskXuanAdmin.xcodeproj](apps/macos-admin/AskXuanAdmin.xcodeproj) |
| [ios-customer](apps/ios-customer/README.md) | 问玄东方 · 用户原生端 | `DongFangApp.xcworkspace` |
| [ios-master](apps/ios-master/README.md) | 问玄大师 · 师傅原生端 | `MasterApp.xcworkspace` |

产品能力与验收边界以[当前产品说明](../askXuan-docs/docs/product/产品现状与能力边界.md)和[四册手册](../askXuan-docs/docs/guides/手册目录.md)为准，目录存在不代表所有客户端功能完全一致或已上架。

## Web 开发与恢复依赖

Web CI 使用 Node.js 22；每个 app 有自己的 `package.json` 与锁文件，本仓没有一次安装所有 app 的根依赖命令。首次使用或清理了 `node_modules` 后，在需要的 app 目录执行 `npm ci`。

从本仓根目录启动统一管理台和寺院管理台：

```bash
npm --prefix apps/web-platform-admin ci
npm --prefix apps/web-temple-admin ci
make clients-up
```

脚本固定端口：寺院 `5173`、统一后台 `5175`；商城业务在统一后台 `/commerce/*`，旧 `/shop/*` 由同一服务提供兼容跳转。只运行某个 app 的 `npm run dev` 时，以其 README / Vite 配置端口为准，不能混用两套端口。

```bash
make clients-check
make clients-logs
make clients-down
```

`/shop/*` 只保留旧书签和旧会话迁移，不再有独立商城应用、依赖安装或构建。兼容页由统一后台生成到 `dist/legacy/shop/index.html`，随同一发布版本交付；不改变寺院 `/temple/` 的独立入口。

`make clients-up` 不启动 H5，也不自动运行 iOS。`OPEN_IOS=1 make clients-up` 可同时打开四角色 iOS 工程。

H5 与管理端同时开发时单独选择空闲端口，例如：

```bash
cd apps/web-h5
npm ci
npm run dev -- --host 127.0.0.1 --port 5186
```

信众入口 `http://127.0.0.1:5186/c`，法师入口 `/m`。后端联调按[后端 README](../askXuan-backend/README.md)准备网关；前端页面可打开不等于接口已可用。

## Apple 应用与构建缓存

在 Xcode 27 中分别打开[用户端](apps/ios-customer/README.md)、[大师端](apps/ios-master/README.md)、[两款 iOS 管理应用](apps/ios/README.md)和[两款 Mac 应用](apps/macos-admin/README.md)。所有业务界面由 SwiftUI、UIKit、AppKit、Charts 和 SceneKit 绘制，通过接口与后端交互。网页更新后，原生功能需要同步开发、测试和发版。

用户端和大师端各自维护 `.xcworkspace`，OpenIM 使用 CocoaPods，WebRTC 通过 Swift Package Manager 解析。已安装依赖的工程直接构建即可。管理端工程使用系统框架。工程定义变更后，按各目录说明重新生成对应 Xcode 工程。

Vite `.vite` 缓存在下次开发启动时重建；npm 下载缓存缺失时可能重新联网下载。`e2e`、`packages/mock-server` 也各自按需 `npm ci`。

`make clients-ios-smoke` 运行用户和大师端的验收脚本，会真实构建、运行模拟器并写入 `e2e/artifacts/ios/`，不是无副作用的状态检查。

## 视觉与品牌权威源

现行方案 A 保留六枚标识及 600 字重字标。文化标题采用 AskXuan Serif 500，正文与操作采用系统黑体，金额和时间使用等宽数字。详见 [19 项文字角色](packages/design-tokens/README.md#文字角色)及[字体来源](packages/design-tokens/fonts/README.md)。

- [packages/brand](packages/brand/README.md)：六身份标识、浅深 Logo、favicon 与 AppIcon；`generate.mjs` 是可编辑母版，`assets/` 为正式导出。
- [packages/design-tokens](packages/design-tokens/README.md)：`tokens.json`、字体、字号与动效令牌；[packages/admin-ui](packages/admin-ui/README.md) 提供管理端共享组件与主题。
- Web/iOS 构建使用已同步的应用资源；H5 的 `src/assets/brand`、后台 `public/logos`、原生 Asset Catalog 均须从正式母包同步。正式构建只依赖本仓及独立 H5 已同步的当前资源。
- 浅色使用米白、松绿与暖金，深色使用深棕、朱砂与暖金；字体、动效与各端差异见[视觉设计与交互手册](../askXuan-docs/docs/guides/视觉设计与交互手册.md)。

本仓与独立 H5 的 `VERSION` 均为 `0.0.1`，一方包与原生产品版本保持一致；iOS 构建号单独管理。本仓日常分支为 `master`；H5 为 `main`。Git 推送、Web/ECS 发布和 iOS 分发是不同动作，更新文档不代表重新部署。
