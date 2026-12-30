# ShellRS App Store 最终版生成提示词

以下是根据最终交付版本整理的复用提示词。最终成品通过真实应用截图和原生字体排版合成，并非完全由图像模型生成。

1.2.0（自己的界面）起，iPhone、iPad、iPhone Duo、创意素材和 Google Play 的图都用 `../source/compose.py` 排版：把各页截图按「种类-页面.png」放进 `zh/`、`en/`，跑一次就出全部尺寸，文案和坐标都在脚本里，和下面的表一致。截图的服务器和设置见 `docs/DEVELOPMENT.md` 的「README 的截图」。

## 所有素材共用

为 ShellRS 制作 App Store 宣传图。使用原始 App 图标以及对应语言、页面和设备方向的应用截图作为输入。应用图标取自项目 `ShellRS/Assets.xcassets/AppIcon.appiconset/AppIcon.png`，不重新设计。截图需要重新拍摄；本目录不再保留图片或压缩包。

背景为完全均匀的暖白纯色 #F3F1EC，主标题和 ShellRS 品牌文字为深石墨色 #1E2B32，强调标题为墨绿色 #007E73，副标题为深灰色 #4D565C。背景不添加渐变、蓝光、光晕、纹理、地平线、阴影、代码图案或终端装饰。整体扁平、简洁，留白充足。

所有宣传文案使用真实字体在最终像素尺寸排字。中文标题使用 PingFangSC-Semibold、副标题使用 PingFangSC-Medium；英文及品牌文字使用 HelveticaNeue-Bold / HelveticaNeue-Medium。字形笔画内部必须使用统一纯色，仅边缘允许正常抗锯齿。不得使用模型重绘文字，不添加浮雕、高光、描边或立体效果。

设备正面平视，黑色细边框，无透视变形。不得虚构硬件型号或声称非官方绘制边框是 Apple 官方模板。应用截图保持原始纵横比，不拉伸、不重绘 UI，不虚构按钮或功能，不重复状态栏。可用虚构示例数据展示实际界面，但不得将预置终端输出和文件列表描述为真实服务器操作结果。浅色外观下拍摄界面；手机上的终端页是深色的，保持实际的样子。

每种语言单独出图，并使用对应语言的应用界面与日期格式。不得加入价格、评分、App Store 徽章、水印或额外宣传文字。导出为 sRGB、8-bit RGB PNG，无透明通道。检查尺寸、文字是否溢出、界面是否失真、强调标题颜色是否统一。

## iPhone 五页，中英文各一套

制作 1206 × 2622 px 竖版。左上放原始 App 图标和 ShellRS；下方两行大标题，第一行深石墨色，第二行墨绿色，再放一行副标题。画布下方放单台正面 iPhone，设备完整可见，统一边框、位置与比例。参考布局：图标左上坐标约 (110,120)，尺寸 142；品牌文字约 (284,151)；两行中文标题约 (104,314)、(104,520)，字号 202；副标题约 (110,735)，字号 49；设备约 (140,837)，尺寸 930 × 1720。英文根据文字长度调字号，保持相同留白。

| 页面 | 语言 | 第一行 | 第二行 | 副标题 |
| --- | --- | --- | --- | --- |
| 终端 | 简体中文 | 终端在手 | 随时掌控 | 随身 SSH 终端，连接你的服务器 |
| 主机 | 简体中文 | 所有主机 | 井然有序 | 分组管理，搜索直达，轻点连接 |
| 状态 | 简体中文 | 服务器状态 | 一目了然 | CPU、内存、磁盘和网络，实时更新 |
| 远程文件 | 简体中文 | 远程文件 | 轻松打理 | SFTP 浏览、上传与下载，一站完成 |
| AI 助手 | 简体中文 | AI 助手 | 就在终端旁 | 查日志、找原因，用你自己的模型服务 |
| 终端 | English | Your terminal | Anywhere | Connect to your servers with SSH. |
| 主机 | English | Every host | Organized | Group, search, and connect in a tap. |
| 状态 | English | Every server | At a glance | CPU, memory, disk and network, live. |
| 远程文件 | English | Remote files | Made simple | Browse, upload, and download with SFTP. |
| AI 助手 | English | AI assistant | By your side | Reads your logs. Uses your own model. |

## iPad 五页，中英文各一套

制作 2752 × 2064 px 横版。展示实际 iPad 布局：终端页面是侧栏菜单和终端；主机页面是列表和旁边的主机详情；服务器状态是十二台主机的网格；远程文件和 AI 助手页面是终端和旁边的工具。上方横向排品牌和宣传文字，下方大幅横向 iPad，保持 4:3 屏幕比例。

参考布局：图标约 (234,88)，尺寸 112；品牌约 (386,110)，字号 94；标题从 (1110,90) 开始，同一行并排，第一段深石墨色、第二段墨绿色，间距 44，中文最大字号 105、英文最大字号 96，按可用宽度缩小；副标题约 (1110,225)，字号 42。设备外框约 (234,300)，尺寸 2284 × 1724，圆角 94；截图区域约 (256,322)，尺寸 2240 × 1680，圆角 72。画面内容不拉伸。

| 页面 | 语言 | 第一段 | 强调段 | 副标题 |
| --- | --- | --- | --- | --- |
| 终端 | 简体中文 | 终端在手 | 随时掌控 | 大屏终端，工具就在右边 |
| 主机 | 简体中文 | 所有主机 | 井然有序 | 分组管理，详情就在列表旁边 |
| 状态 | 简体中文 | 服务器状态 | 一目了然 | CPU、内存、磁盘和网络，实时更新 |
| 远程文件 | 简体中文 | 远程文件 | 轻松打理 | 终端与 SFTP 文件，同屏协作 |
| AI 助手 | 简体中文 | AI 助手 | 就在终端旁 | 查日志、找原因，用你自己的模型服务 |
| 终端 | English | Your terminal | Anywhere | Room to work, with the tools on the right. |
| 主机 | English | Every host | Organized | In groups, with details beside the list. |
| 状态 | English | Every server | At a glance | CPU, memory, disk and network, live. |
| 远程文件 | English | Remote files | Made simple | Your terminal and SFTP files, side by side. |
| AI 助手 | English | AI assistant | By your side | Reads your logs. Uses your own model. |

## iPhone Duo 内外屏各五页，中英文各一套

内屏（`duo`）2853 × 2007 px 横版，版式和文案同 iPad，设备圆角更大。拍摄时把侧栏收成图标栏：状态页排得下两列，主机页放得下列表和旁边的详情；终端字号 11，命令不折行；终端页打开系统监控，对得上「工具就在右边」。

外屏（`duo-cover`）1398 × 2034 px 竖版，文案同 iPhone。画布接近方形，两行大标题会把设备挤小，所以品牌一行、标题两段并排一行、副标题一行，下面放完整的设备，高约 1478；书脊一侧（左）的两个角接近直角，外侧两个角是大圆角，和实物一致。

内外屏在同一台 iPhone Duo 模拟器上拍：`simctl io <udid> screenshot --display=1`（外屏）、`--display=3`（内屏），都加 `--mask=ignored`。展开用 UI 测试里的 `XCUIDevice.shared.hinge?.angle = .pi`，要 iOS 27.3 的模拟器，27.2 上报「Setting hinge angle is unsupported」；`simctl` 没有折叠命令。

## Google Play，中英文各一套

手机 1080 × 2160 px（长边不能超过短边的两倍），版式和文案同 iPhone；平板 2560 × 1600 px，版式和文案同 iPad。

置顶大图（`feature`）1024 × 500 px，PNG 或 JPEG，不超过 15 MB。左边是文字，右边两台手机（终端和状态）伸出画布底边；不放应用图标，商店里它旁边就有。文案：「终端在手 / 随时掌控 / SSH · 服务器状态 · SFTP」，英文「Your terminal / Anywhere / SSH · Server status · SFTP」。

## 创意素材，中英文各两张

产品页标题图（`header`）3840 × 1646 px，搜索结果图（`search`）3840 × 2560 px，都用 PNG。苹果在不同设备和位置会裁掉四周，只保证安全区里的看得到：标题图是从 (1097,493) 起的 1646 × 661，搜索图是从 (836,765) 起的 2168 × 1030。标题和副标题必须整个在安全区里，两侧和下面的设备可以被裁。

标题两段并排一行、居中，第一段深石墨色、第二段墨绿色；下面一行副标题；再下面居中放一台横向 iPad，伸出画布底边，两侧各一台完整的 iPhone。标题图：标题顶部 493，字号中文 188、英文 138，副标题 72，iPad 宽 1560，iPhone 宽 520；iPad 是终端和文件，手机是主机和 AI 助手。搜索图：标题顶部 765，字号中文 200、英文 176，副标题 88，iPad 宽 2080，iPhone 宽 700；iPad 是主机列表和详情，手机是状态和远程文件。改了文案要重新量标题有没有出安全区。

| 用途 | 语言 | 第一段 | 强调段 | 副标题 |
| --- | --- | --- | --- | --- |
| 产品页标题 | 简体中文 | 终端在手 | 随时掌控 | SSH · 主机管理 · SFTP |
| 产品页标题 | English | Your terminal | Anywhere | SSH · Hosts · SFTP |
| 搜索结果 | 简体中文 | SSH · SFTP | 一手掌控 | 主机管理 · 远程文件 · 端到端加密同步 |
| 搜索结果 | English | SSH & SFTP | Within reach | Hosts, files and end-to-end encrypted sync |

实际上传前按 App Store Connect 当时的规格及预览裁剪结果再次核对。
