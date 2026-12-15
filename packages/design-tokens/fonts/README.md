# AskXuan Serif

Noto Serif SC 600, redistributed under SIL Open Font License 1.1 (see OFL.txt).
Official source: https://github.com/google/fonts/tree/main/ofl/notoserifsc
Static delivery: https://fonts.gstatic.com/s/notoserifsc/v35/H4cyBXePl9DZ0Xe7gG9cyOj7uK2-n-D2rd4FY7RcrCWv.ttf

Family renamed to AskXuan Serif / AskXuanSerif-Semibold. All source glyphs retained.
The TTF is shared by both native iOS app targets. Web loads unicode-range WOFF2 subsets; the complete WOFF2 remains the source for deterministic subset generation.

Source SHA-256: 8f0a6604f5c914c190a480948dab6d29417250cf204b3cd6acdb4fbe8ce1921e

## 方案 A

保留上面的品牌字标资源。文化标题使用 500 字重的 AskXuanSerif-Medium.ttf。它同时是 iOS 的完整字体与 Web 分片的源。拉丁字母、日期和金额使用 Inter 的本地拉丁子集，保留等宽数字特性。授权见 [宋体](OFL.txt) 和 [Inter](inter/OFL.txt)。

在独立工具环境安装 fonttools[woff]。从 [Noto Serif SC](https://github.com/google/fonts/tree/main/ofl/notoserifsc) 和 [Inter](https://github.com/google/fonts/tree/main/ofl/inter) 下载变量字体，保存为 SerifVF.ttf、Inter.ttf，并把 Inter 的 OFL.txt 保存为 Inter-OFL.txt。脚本在转换前校验原始字体摘要。在前端仓根目录运行以下命令。

```sh
python3 scripts/prepare-typefaces.py /path/to/sources
python3 scripts/build-web-fonts.py --medium
python3 scripts/build-web-fonts.py --medium --check
python3 scripts/build-web-fonts.py --check
```

原生完整字库和 Web 分片来自同一份字形。中文字体仅加载所需的分片。H5 独立仓通过 src/theme/fonts 下的 medium、web 与 inter 目录随应用分发。
