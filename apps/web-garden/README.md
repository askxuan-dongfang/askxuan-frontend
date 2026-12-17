# 云岫 · 云端礼佛

问玄东方的 Three.js 园区与 Node.js 实时服务。香客和建筑使用原创模型，造像含原创雕塑和馆方公开授权的三维资料，未读取参考站源码、模型或账户。本地体验不依赖问玄主站、商城、问事或预约数据。

## 本地运行（仅用于开发）

使用 Node.js 24.20 或 26.9。在本目录用 `npm ci` 安装锁定依赖，`npm start` 构建页面并监听回环地址。停止后公用记录保留在 `.local/garden.sqlite`，WebSocket 位置与座位为临时状态。开发模式的首次管理员注册面向本机，不能直接暴露到互联网。

- [进入栖霞院](http://127.0.0.1:5198/?site=0) · [图文版](http://127.0.0.1:5198/reading) · [管理台](http://127.0.0.1:5198/studio)
- 首次访问管理台时，自行设置本机首位平台管理员和口令。没有预置口令。访客可以单独注册，管理员可以将某普通账号指派到一座寺院。只在可信的本机环境中使用。若当前为访客账号，可从游记退出再登录。
- `npm run build` 生成 `dist/index.html`。文件双击为单人演示，仅有本机寄语和设备可用的朗读，不能取代后端、模型、登录与多人功能。依赖缺失时在独立站目录运行 `npm ci`。
- `npm test` 运行地图、雕像入口、角色动作、同房、占座、审核、分寺权限、活动、模型协议和设备端听写测试。Mac 听写未安装的环境会跳过对应测试。本机测试的账号和模拟交易写入内存或临时数据库。不要提交 `.local`、录音或用户资料。

## 问玄托管

- 首页虚拟园区、旧路径 /c/quiet 和 /yunxiu/ 共用 H5 登录。/yunxiu/reading 支持图文浏览。运营中心的 /admin/marketing/garden 只对问玄平台超级管理员开放。独立站的本机开发账号和旧试单接口在托管版禁用。
- 运行端包含 dist/index.html、服务端模块、platform.mjs 和 ws 依赖。指定 GARDEN_STORE、PORT、GARDEN_PUBLIC_URL（用户端 HTTPS 目录，含末尾斜线）、GARDEN_ADMIN_ORIGIN（管理端 HTTPS 来源）、GARDEN_PLATFORM_API（问玄网关来源，回环或 HTTPS）。缺项时不能以托管模式启动。
- 用户端由 H5 接管 /yunxiu/ 和 /yunxiu/reading。反代 /yunxiu/park/ 到园区服务根目录，保留外部 Host、Origin 和 WebSocket Upgrade。管理端仅代理 /yunxiu/park/studio。两端都将 /yunxiu/api 转给园区 /api，转发 Authorization，不转发站点 Cookie。旧 /yunxiu/studio 跳转统一管理台。停用旧入口口令和初始化码。
- 园区每次请求通过问玄 /api/v1/auth/access 复核角色和编号。实时连接使用仅限该寺院、一次有效的短期入场凭证。游记按问玄身份保存。万象心意使用问玄统一模拟收银台。服务端定价、校验归属、保存期限和付款状态。
- 语音祈愿跟随问玄管理台「模型与连接 → 默认用途 → 聊天」，只对已登录信众开放。以寺院和殿位设置角色语气、开关和中文音色。模型不可用时如实提示，不切换连接。上游未产生令牌而拒绝服务时，归还该次每日免费提问额度，保留每分钟请求限制。
- 浏览器授权后，单声道 PCM 在问玄服务器听写，识别结果送到配置的聊天模型，回答再合成为声音。没有手动校稿步骤。仅保留页面本次对话的短上下文，不写入问事历史或同房广播。连续对话需访客勾选。服务端语音不可用时网页可用浏览器语音能力，界面显示实际处理方式。
- 发布前先运行用户端、管理台、园区与 AI 服务测试。保留旧版入口、运行参数、数据库和网关配置的私有备份。不要将运行密钥、私有日志或账号文件放入源代码和浏览器包。

## 托管版语音运行环境

在家服独立目录安装锁定版本的 sherpa-onnx-node 2.0.4，保留对应平台的可选二进制依赖。参照 [Sherpa ONNX 的 Node 接入说明](https://github.com/k2-fsa/sherpa-onnx/tree/master/nodejs-addon-examples) 准备以下两个语音资源，核对 SHA-256 后解包到同一目录。只在服务端设置 GARDEN_SPEECH_DIR。启动子进程的服务账号需要该目录的只读和执行权限。语音工作进程不继承主服务的连接凭据。

- [Zipformer 中文听写](https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-zipformer-ctc-small-zh-int8-2025-07-16.tar.bz2) `6a71c0cc442ba85ac1455ca23e4561e2a1ef18e55269a184a649d54e9cd0524c`
- [Kokoro 多音色朗读](https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_0.tar.bz2) `72c347230107ef8a31098ec4d468a605244beef5f1ed00db97efa13518800653`

园区接口请求体限制 2176 KiB，前置反代可设为 3 MiB，录音不超过 45 秒。语音工作进程通过 IPC 处理单声道 PCM 与返回的 WAV，核心对话模型仍由问玄提供。线上不提供任意文字合成或独立听写接口。音频处理故障时不要用固定祝福假装回答。

## 造像鉴赏与地区切换

从工具栏「造像鉴赏」或「我的祈愿」进入馆藏页，保留七地区 30 件、组作品的独立鉴赏和原有标尺。馆藏不再自动挂到殿堂。原来的 ?site=0&view=bronzes 链接可继续使用。

### 虚拟祈福与殿堂取材

点左上角选择地区、殿堂和主尊，或点「观像」旋转、放大、看背面，再前往此殿。?site=21&view=halls 打开造像页，?site=21&hall=3 走向法轮殿。7 个地区分 8 个虚拟房间，收录 22 个殿位、32 尊。中国的佛殿与道观民俗分房。0 至 20 保留旧院落、角色配置、心愿及记录。21 至 28 只在虚拟祈福内使用，按各房收录的实际殿数开放角色和坐席。后台沿用问玄默认模型。

temples.js 中的 12 处寺观仅为取材出处，未建立或关联「找寺庙」记录、场所账号、预约和收款。22 个殿位采用参考照片建模的 32 尊造像，见[取材表](design/HALLS.md)。远景、遮挡和背面有补作，未按实物测绘。

园区使用每殿一份 hall 网格，观像时按需载入 detail。每份模型以内容决定编号，压缩前的 GLB 校验值和两个发布文件的校验值记录在 design/altars.json。仅导出几何数据、法线和材质属性。照片、原始工程和导出母本保存在本机。网格加载沿用原有 bronze 二进制服务。加载失败时才用 sanctuary.js 中的早期轻量模型。

从本机已核对的 GLB 文件重新生成运行网格时，在本应用目录执行下列命令，参数为按 study 名分目录存放同名 GLB 的路径。正常构建无需准备母本。

```sh
node design/pack-altars.mjs /path/to/approved-models
npm run build
npm test
```

以下命令的第一条生成带细节网格的离线预览，后两条只导出旧回退模型。

```sh
node design/gallery.mjs /tmp/halls.html --halls
node design/pack.mjs /tmp/halls.bin --halls
blender --background --factory-startup --disable-autoexec --python-exit-code 1 --python design/halls_blend.py -- /tmp/halls.bin /tmp/halls.blend
```


[韩国七件与 KOGL 来源](design/NOTICE.md) · [其他六地区的 23 件作品、授权与制作说明](design/REGIONS.md)。网页用的两级模型由服务器从 dist/bronzes 提供。所有地区切换均在本页进行，离线版 gallery.html 内嵌鉴赏网格。

## 原创造像和 Blender

原有 21 座虚拟院落共 126 个殿位，匹配新形制的主尊在网页里也会更新。下面的基础工程保留 17 类原始造像和地区配色。按原有站点序号保留对应的访问记录和后台设置。浏览器实时渲染使用 carving.js、pilgrim.js 和 traveller.js。下面两条命令生成分地区可编辑的 Blender 文件。导出的是静态网格、顶点色与材质，网页的交互与动作仍由代码控制。

```sh
node design/pack.mjs /tmp/temples.bin
blender --background --factory-startup --python-exit-code 1 --python design/assemble.py -- /tmp/temples.bin /tmp/yunxiu.blend
```

## 本机开发模式的祈祷回应

1. 从“祈愿 → 祈祷回应”选择虚拟角色，或点院里的造像。未接模型时页面只允许试听固定示例，不会录音。启用对话服务后点“开始说话”，说完停顿约 1.25 秒即自动回应，也可点“说完了”。单段 45 秒，静音超时会停录。
2. 可以重听、打断、改用文字或导入短语音。连续对话默认关闭，主动勾选后从下一次提问开始，在回复播放结束后重新聆听。按停止、关闭面板或切换后台即停止。声音和当次对话不会写入数据库或广播给同房访客。
3. 管理台可设置统一模型和 126 个位置的独立覆盖。优先填写“原生语音模型”和“语音音色”，使用支持音频输入、音频输出的服务即可直接收发声音，无需再配单独的听写和朗读。使用文字模型时则沿用后台识别、对话和语音合成，界面不要求校对。原生语音模式只带上可用的文字上下文，不留存上轮音频。
4. 外部服务仅在设置了服务端地址和模型标识后接通。语音可能被交给所选服务处理。无麦克风权限可打字。系统语音为 `macos`，可选 tingting、meijia、elder、reed、sandy、eddy。

## 旅人

打开“装束”可使用入山、拾花、听雨和晚照四套原创搭配，细调衣履、面容、发饰和动作。行囊可选轻装、卷轴包或采花篓。拖人物旋转或点“看背面”。预览不会写入同房，点击“穿这一套”才会应用。衣服默认随院换装。

## 互动与留影

- 旅人装束支持拖转、正背面切换、11 个动作预览及 960 × 1280 PNG 留影。造型为项目自制几何与程序动画。手部与步幅由骨骼关节和行进距离驱动，携带瓦片期间使用双手搬运动作。
- 在花愿树挂愿，或写明灯寄语，可从记录跳回原位置。还愿会在原来的灯下显示莲花。灯的可见性由本机和个人账号分别控制，公开仅在审核通过后进入其他访客的灯树。仅链接分享可单独打开。删除、撤回和失效会刷新显示。lanterns.js 负责灯期和稳定位置。
- 本机多人版可向茶亭同庭在线访客递一杯茶。可收下或留给下一位，离开时未领的茶归入公用茶桌。共享数据保留在本机服务。
- 管理台可查看各殿回应的配置缺项。这里仅核对服务和模型配置，不能替代远端供应商实测。

## 本机开发可替换的服务

本项目不安装或启动本地大语言模型。仅在自行接入有权使用的兼容供应商时，把服务根路径和相应凭据配置到启动进程，之后在管理台填写对应模型和音色。根路径应包含供应商需要的版本前缀。配置外部服务后，相关文字或录音将发送到已配置的服务，需在启用前确认使用授权和隐私告知。

| 项目 | 服务端变量 | 使用的协议 |
|---|---|---|
| 通用地址 | GARDEN_AI_BASE_URL / GARDEN_AI_KEY | 各项能力可共用 |
| 原生语音 | GARDEN_AUDIO_BASE_URL / GARDEN_AUDIO_KEY | POST chat/completions，input_audio 输入和 WAV 输出。未指定时沿用通用或对话地址。 |
| 对话 | GARDEN_CHAT_BASE_URL / GARDEN_CHAT_KEY | POST chat/completions |
| 转写 | GARDEN_STT_BASE_URL / GARDEN_STT_KEY | POST audio/transcriptions，multipart |
| 合成 | GARDEN_TTS_BASE_URL / GARDEN_TTS_KEY | POST audio/speech，MP3 |

服务根路径仅支持 HTTPS 或本机回环地址。密钥不在网页或数据库中编辑。对话、听写和语音可分别切换。管理台可见启用状态，未接通会提示。兼容接口在本机模拟服务上验证过，未使用真实外部商户或模型凭据。

## 运行资产与复现

- native/Transcribe.swift 使用系统已安装的 zh_CN 语音模型。在具备相应 SDK 与模型的 Mac 上运行 `npm run build:speech` 重建。其他系统可接兼容语音服务。没有把模型和本机二进制打进网页。
- 后端文件为 server.mjs、community.mjs、voices.mjs、mac-voice.mjs。访客和管理界面为 garden.js、pages.js、prayer.js。空间配置、建模、交互与图录为 guide.js、figures.js、scene.js、traveller.js、illustrations.js。

## 数据与边界

本机游记、偏好与计数保存在对应浏览器内，同一浏览器的使用者可以看到。不填写敏感信息。个人账号数据独立，备份和恢复会明确提示覆盖。灯火、茶、瓦与匿名标记由本机服务按院保存。仅同庭可见实时姿态。持链接可见的记录可以撤回。公开申请需要管理员审核。管理员管理公开内容、活动和名册，不能从管理台读私人游记或祈祷对话。此处所有订单都是模拟数据，未连接商户。


## 万象心意

登录问玄后，从「祈愿」或「祈福堂」进入万象心意，也可打开 `/yunxiu/reading?view=offerings`。在「我的祈愿簿 → 模拟收支」或 `/yunxiu/reading?view=receipts` 可以查看订单、继续支付、取消、模拟失败、整单退款或切换已拥有的装束。免费项目保留。寄语、追思资料和署名只给本人查看。

托管版的下单与付款由问玄 H5 宿主调用 payment-service。仅当问玄模拟模式开启且真实通道关闭时可创建万象订单，金额单位为人民币分。万象只归平台，不计入寺院或法师应付。独立本机版的演练数据库不参与问玄对账。上线前须建立 `askxuan_payment.garden_order` 表并同步发布支付、财务服务以及 H5 和两管理端所需的网页增量。
