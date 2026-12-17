> 本页记录韩国七件。其余六地区见[新增作品的来源和授权](REGIONS.md)。

# 问玄东方 · 馆藏造像来源

授权标示为 **국립중앙박물관（韩国国立中央博物馆）**。以下七件作品的三维数据和所用的四套原始色彩贴图均由馆方发布，采用[공공누리 제1유형 / KOGL Type 1](https://www.kogl.or.kr/info/licenseType1.do)。保留作者、题名、出处和变更说明。本项目与该馆没有隶属或代言关系。数字展示不涵盖指定文物的实物复制许可，馆方[另有说明](https://www.museum.go.kr/MUSEUM/contents/M0505000000.do?relicId=4358&schM=view&searchId=search)。

| 造像与馆藏页 | 原题 | 编号 | 通高（毫米） | 官方文件 |
| --- | --- | --- | ---: | --- |
| [金制如来坐像](https://www.museum.go.kr/MUSEUM/contents/M0505000000.do?relicId=767&schM=view&searchId=search) | 금제 여래좌상 | bon014752 | 122 | [3D 数据](https://www.museum.go.kr/afile/fileDownloadById/31714) |
| [金制如来立像](https://www.museum.go.kr/MUSEUM/contents/M0505000000.do?relicId=768&schM=view&searchId=search) | 금제 여래입상 | bon014753 | 140 | [3D 数据](https://www.museum.go.kr/afile/fileDownloadById/31718) |
| [金铜观音菩萨立像](https://www.museum.go.kr/MUSEUM/contents/M0505000000.do?relicId=1978&schM=view&searchId=search) | 금동 관음보살 입상 | ssu001637 | 203 | [3D 数据](https://www.museum.go.kr/afile/fileDownloadById/31750) |
| [金铜观音菩萨坐像](https://www.museum.go.kr/MUSEUM/contents/M0505000000.do?relicId=1255&schM=view&searchId=search) | 금동관음보살좌상 | duk003310 | 129 | [3D 数据](https://www.museum.go.kr/afile/fileDownloadById/31669) |
| [金铜药师佛立像](https://www.museum.go.kr/MUSEUM/contents/M0505000000.do?relicId=1191&schM=view&searchId=search) | 금동약사불입상 | duk002648 | 226 | [3D 数据](https://www.museum.go.kr/afile/fileDownloadById/31663) |
| [金铜半跏思惟像 · 日月冠](https://www.museum.go.kr/MUSEUM/contents/M0505000000.do?relicId=4358&schM=view&searchId=search) | 금동 반가 사유상 | bon002789 | 815 | [3D 数据](https://www.museum.go.kr/afile/fileDownloadById/34914) |
| [金铜半跏思惟像 · 三山冠](https://www.museum.go.kr/MUSEUM/contents/M0505000000.do?relicId=1256&schM=view&searchId=search) | 금동 반가사유상 | duk003312 | 908 | [3D 数据](https://www.museum.go.kr/afile/fileDownloadById/34916) |

网页保留出处链接。七件作品的测量和原始几何文件校验值见 [measurements.json](measurements.json)。依据韩文三维资料页校准高度，统一缩放 XYZ，未将宽、深分别拉伸。日月冠一件的[英文藏品页](https://www.museum.go.kr/ENG/contents/E0402000000.do?relicId=4358&schM=view)写 832 毫米，韩文三维页写 815 毫米，原 OBJ 的竖直跨度为 819.4792。当前采用 815 毫米。网络展示调整过方向、法线、材质、压缩和细节层次。四件 OBJ 使用原 UV 表面的采样色，另外三件 PLY 使用程序化拟金。虚拟佛殿为便于观看，统一放大殿内实例，鉴赏模式使用米制坐标和独立取景。摄像机缩放不表示显示器上的像素与实物大小一致。

## 再生成

一般运行只需安装项目锁定依赖、执行 npm run build 和 npm test。已转换的二级网格在 bronzes，浏览器访问静态路径时保留 /yunxiu/park/ 前缀。需要重建扫描资产时，使用单独的临时目录存放馆方下载件，文件名为馆藏网址中的数字编号和 .zip 扩展名。每个包选用 measurements.json 所列的原始成员。将四组同名原 OBJ 和配套基础色 JPG 放在 textures/数字编号/ 下，排除法线贴图，外层下载如有中断应使用校验通过的原始成员。

1. 用安装了 NumPy 的 Python 3 运行 `python3 design/unpack.py <档案目录> <网格目录>`。
2. 用 Blender 后台运行 `blender -b --factory-startup --python-exit-code 1 --python design/museum_blend.py -- <网格目录> <贴图目录> <输出.blend>`。输出的 .blend 和同名 .json 应保留在同一目录。
3. 运行 `blender -b <输出.blend> --python-exit-code 1 --python design/bake_surface.py -- <网格目录>`，再运行 `python3 design/pigment.py <网格目录>`。
4. 运行 `node design/encode.mjs <网格目录> 767 768 1978 1255 1191 4358 1256`，再运行 `npm run build` 和 `npm test`。使用 `node design/gallery.mjs <输出.html>` 可生成无需联网的三维鉴赏文件。

原有 17 种原创造像在 carving.js 中保留，未匹配馆藏的殿位仍采用原创设计。七尊馆藏的来源和数字重绘范围仅限于本表。
