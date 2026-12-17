# 网页朱砂标志

全尺寸矢量和浏览器小图由 web/ 管理。网页的主标保留日轮、山形与河道，师傅、寺院、商城、平台和东方珠作各用一枚独立图形。深浅主题共用同一套朱砂图形。16 至 24 像素优先用 -small.svg，较大图用同名主标。网页安装图标保留完整安全边距。

在前端根目录执行 `node scripts/sync-web-seals.mjs --write` 同步到版本化的公开目录，使用 `node scripts/sync-web-seals.mjs --check` 核验。独立 H5 仓库存在时一并核对，修改后分别提交。新增版本需同步更新 HTML 和入口组件的版本目录。

Web 管理台共用 packages/admin-ui/components/BrandLogo.vue。商城复用运营管理台的外壳，进入商城工作区后切换商城标志。H5 功能图形在独立仓库内维护。原生资源的生成流程保持原状。
