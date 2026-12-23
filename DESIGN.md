---
name: "Bifrost"
description: "石墨黑与黄色的原生 macOS 定位仪表工作台"
colors:
  gold: "rgb(94% 82% 20%)"
  pale-gold: "rgb(96% 91% 64%)"
  paper: "rgb(94% 94% 90%)"
  dim: "rgb(65% 69% 67%)"
  graphite: "rgb(6.5% 7.5% 7.8%)"
  separator: "rgb(255 255 255 / 12%)"
  surface: "rgb(255 255 255 / 2.5%)"
  input-ground: "rgb(255 255 255 / 4%)"
  selected-navigation: "rgb(94% 82% 20% / 10%)"
  selected-route: "rgb(94% 82% 20% / 8%)"
  selected-route-stroke: "rgb(94% 82% 20% / 80%)"
typography:
  caption:
    fontFamily: "LXGW WenKai Lite Light, Josefin Sans"
    fontSize: "11pt"
    fontWeight: 300
  label:
    fontFamily: "LXGW WenKai Lite Light, Josefin Sans"
    fontSize: "12pt"
    fontWeight: 300
  small:
    fontFamily: "LXGW WenKai Lite Light, Josefin Sans"
    fontSize: "13pt"
    fontWeight: 300
  body:
    fontFamily: "LXGW WenKai Lite Light, Josefin Sans"
    fontSize: "14pt"
    fontWeight: 300
  item:
    fontFamily: "LXGW WenKai Lite Light, Josefin Sans"
    fontSize: "15pt"
    fontWeight: 300
  body-heading:
    fontFamily: "LXGW WenKai Lite Light, Josefin Sans"
    fontSize: "16pt"
    fontWeight: 300
  section:
    fontFamily: "LXGW WenKai Lite Light, Josefin Sans"
    fontSize: "17pt"
    fontWeight: 300
  brand:
    fontFamily: "system-ui"
    fontSize: "15pt"
    fontWeight: 400
    letterSpacing: "0.8pt"
  heading:
    fontFamily: "LXGW WenKai Lite Light, Josefin Sans"
    fontSize: "20pt"
    fontWeight: 300
  page:
    fontFamily: "LXGW WenKai Lite Light, Josefin Sans"
    fontSize: "22pt"
    fontWeight: 300
  value:
    fontFamily: "LXGW WenKai Lite Light, Josefin Sans"
    fontSize: "24pt"
    fontWeight: 300
  timer:
    fontFamily: "LXGW WenKai Lite Light, Josefin Sans"
    fontSize: "28pt"
    fontWeight: 300
rounded:
  coordinate: "5pt"
  input: "6pt"
  selection: "7pt"
  section: "8pt"
spacing:
  micro: "5pt"
  tight: "6pt"
  small: "8pt"
  label: "10pt"
  row: "12pt"
  input: "14pt"
  section: "16pt"
  library: "18pt"
  panel: "20pt"
  separator-inset: "22pt"
  group: "24pt"
  deck: "26pt"
  page: "38pt"
components:
  button-primary:
    backgroundColor: "{colors.gold}"
    textColor: "#000000"
    typography: "{typography.item}"
    width: "112pt"
    height: "36pt"
  button-secondary:
    textColor: "{colors.dim}"
    typography: "{typography.label}"
    width: "136pt"
    height: "28pt"
  button-quiet:
    textColor: "{colors.dim}"
    typography: "{typography.label}"
    rounded: "{rounded.selection}"
  navigation-selected:
    backgroundColor: "{colors.selected-navigation}"
    textColor: "{colors.gold}"
    rounded: "{rounded.selection}"
    width: "46pt"
    height: "48pt"
  route-row-selected:
    backgroundColor: "{colors.selected-route}"
    textColor: "{colors.paper}"
    typography: "{typography.item}"
    rounded: "{rounded.selection}"
  duration-input:
    textColor: "{colors.paper}"
    typography: "{typography.timer}"
    rounded: "{rounded.input}"
    padding: "7pt 14pt"
    width: "156pt"
  pace-input:
    textColor: "{colors.paper}"
    typography: "{typography.value}"
    rounded: "{rounded.input}"
    padding: "7pt 14pt"
    width: "156pt"
  app-section:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.section}"
    padding: "20pt"
---
# Design System: Bifrost

## Overview

**Creative North Star: "路线工作台"**

这是一套已由用户批准并应用到原生 macOS 定位工具的紧凑视觉系统：石墨黑底、黄色轨迹与选中反馈，配以轻字重中西文字体和线迹图标。路线、坐标、设备准备、日志与帮助共用同一外壳；信息和操作保持稳定，运动只解释选中、页面切换、焦点和回放进度的出现。

本次是批准预览 `../design/ui-v5/` 的正式应用采纳，替换原蓝绿浅色视觉值，并保留工具的功能与原生交互约束。规范来源为 `Sources/Views.swift`、`LatinInput.swift`、`MotionStyle.swift`、`ConsoleIcon.swift`、`AppPages.swift`、`PaceInput.swift` 和 `Main.swift`。产品行为以 `README.md` 和模型实现为准，不另造产品定位。

**Key Characteristics:**
- 石墨黑连续底面，细分隔线组织工作区。
- 霞鹜文楷 Light 与 Josefin Sans Light 按字符分段，紧凑字号形成层级。
- 黄色用于轨迹、主要操作与选中；设备状态同时保留文字。
- 输入文字位置稳定，系统减少动态效果时取消位移、缩放和共享几何运动。

前置 token 记录实际源码值；颜色以 SwiftUI 十进制分量的精确百分比表示，尺寸均为 macOS 逻辑点。源码优先于预览和十六进制近似（石墨黑常被简称为 #111314）。字体的跨脚本分配须遵守 Typography；token 中的字体列表不是让渲染器自行回退的生产实现。

原文档快照保留在 `../build/production-ui-backup/LocationConsole-source/`。`.impeccable/design.json` 只扩展状态、运动、图标和原生边界；HTML/CSS 是设计面板示意，不是替代 SwiftUI/AppKit 的生产实现。

## Colors

### Primary
- **黄色 / gold**：全局 tint、轨迹、主要动作、选中图标、输入焦点、光标与选区。
- **淡黄色 / pale-gold**：路线页「检查环境」次要按钮的文字。

### Neutral
- **石墨黑 / graphite**：整个工作区的连续底面。
- **纸白 / paper**：主要文字、坐标轴和计划位置估算点。
- **灰绿 / dim**：辅助说明、未选图标与禁用输入文字。
- **separator**：侧栏、路线库、画布标题、回放设置和状态带的细分隔线。
- **surface / input-ground**：分区和局部输入底色的极淡白色层。
- **selected-navigation / selected-route / selected-route-stroke**：导航底板、路线选中底板和其边界。

错误、待处理和其他页面的停止操作仍使用 SwiftUI 语义橙色，不把它当成新增固定品牌色。路线页的开始与停止使用同一个黄色按钮，文字与图标为黑色。设备连接圆点以黄色或灰绿表示，并显示文字状态。

**The Truthful Status Rule.** 设备连接、计划进度与手机实际位置是不同信息；预览与计划完成不能表示实测成功。

## Typography

**Display Font / Body Font:** 中文使用内置 `LXGWWenKaiLite-Light.ttf`（PostScript 名 `LXGWWenKaiLite-Light`）；Latin 使用内置 `JosefinSans.ttf`，显式设置 `wght = 300`。不依赖默认字体回退来处理混排。顶部「Bifrost」沿用界面英文的 Josefin Sans Light（wght=300），字号 15 pt、字间距 0.8 pt。文字以 CoreText 实际字形轮廓的中心对齐 22 pt 图标中心，避免字体行框的升部、降部留白导致视觉偏高；不使用固定像素位移。

`ConsoleFonts.text` 把 ASCII、′、″、°、− 分配给 Latin 字体，其余字符分配给中文字体。输入使用同一个 Josefin Sans Light 原生编辑器。字号来自前置 token 与 `ConsoleType`；不再使用旧系统字体的蓝绿版层级，也不擅自加粗数字。

### Hierarchy
- **page / heading**：辅助页页标题和路线标题。
- **section / brand / body-heading**：分区、应用名称与画布空态。
- **item / body / small / label / caption**：列表名称、按钮、正文、元数据和坐标轴，逐级紧凑。
- **value / timer**：距离、速度、配速与时长。数值的真实字形与间距由 Josefin Sans 实现；没有新增等宽字体体系。

原生 NSMenu、NSAlert 和系统文件面板内部的字体与焦点由 macOS 管理。应用自绘文字遵守上述混排；不能为了统一字体而替换原生确认或选择行为。

## Layout

窗口最小 1120 × 700 pt，默认 1360 × 860 pt；隐藏系统标题栏，顶部品牌栏左侧为窗口控制预留 92 pt。顶部栏高 56 pt，图标 22 pt；其下为固定 64 pt 图标导航、1 pt 分隔线和弹性内容区。

路线库宽 220 pt，内边距 18 pt，独立滚动。导航点击区域为 46 × 48 pt，图标 22 pt；上部放路线、坐标、环境、日志，下部放控制台与帮助，入口带 help 和无障碍名称。路线标题区高 58 pt、水平内边距 25 pt，路线名称中间截断并保留完整 help。

轨迹画布弹性填充右侧空间，左右内缩 22 pt。回放设置横跨内容区，水平边距 26 pt，分组间距 24 pt；时长与配速框总宽 156 pt，内部横向 14 pt、纵向 7 pt。输入内部文本视图高 35 pt。回放设置采用轻量主次方案：左侧数据区宽 538 pt，操作组靠右对齐内容边距，与数据区之间用弹性进度区域连接，进度区域两侧各留 24 pt。开始回放使用 112 × 36 pt 的原生 prominent label 框，实际外框约 136 × 44 pt；下方检查环境为 12 pt 灰绿文字、136 × 28 pt 无底色入口，二者间距 4 pt。操作组按整个底部操作区垂直居中，上下各留 20 pt；右侧操作组保持靠右，上下居中。空闲时不保留旧提示条的空白占位。按钮字体保持既有样式。按钮 token 的宽高是 label 框尺寸，最终原生按钮外框由平台样式决定。

辅助页滚动内容使用 38 pt 边距和 22 pt 分区间距；AppSection 内边距 20 pt。活动会话和状态带占据独立高度，不覆盖操作。窗口收缩保持导航与路线库，压缩弹性画布；长路线名、提示和错误允许截断或滚动。没有网页断点或移动端单列布局。

## Elevation & Depth

平面石墨黑底、极淡白色分区与细描边组织层次；应用自绘面板没有投影、模糊或浮起卡片。原生控件深度由 macOS 管理。画布网格用白色 4.5% 透明度，轴线用纸白 65% 透明度；它们用于读取路线形状，不暗示地图或实测精度。

页面与选中变化使用 240 ms 自然减速曲线 `(0.16, 1, 0.3, 1)`；页面进入淡入并向右偏移 7 pt 后归位，退出淡出。导航与路线选中底板共享几何跟随，轨迹交叉淡化。按钮与输入反馈为 130 ms ease-out。

**The Stable Reading Rule.** 输入文字、数值基线与点击区域不随反馈动画漂移；仅标签按下时缩至 98%，原始点击矩形保持不变。

系统减少动态效果时取消页面偏移、按钮缩放和共享几何运动，只保留 80 ms 短淡化与颜色反馈。默认读取系统设置；夹具覆盖值仅供导出验证，不能修改用户系统设置。

## Shapes

以细线、开放轮廓和小圆角为主：坐标底框、输入反馈框、选中底板和分区面板分别复用前置圆角 token。分区描边为 0.7 pt；常规分隔线为 1 pt。自绘图标在 24 pt 网格上统一 1.3 pt 线宽、圆端点和圆连接，按最终图标尺寸同比缩放；生产只使用 `ConsoleGlyph` 和 `ConsoleIcon` 的完整图标集合，菜单通过同路径生成 template NSImage。

轨迹线宽 2.5 pt，圆端点与圆连接；起终点有「起 / 终」文字，距离小于 24 pt 时横向错开。不要只用颜色区分起终点。

## Components

### Buttons

开始回放用 `.borderedProminent`、黄色 tint 和黑字；检查环境用无底色文字入口、12 pt 灰绿辅助文字与 QuietTextStyle。文字入口悬浮时只从 dim 轻微提亮至 paper，按下只改变文字透明度；不绘制矩形底色、不缩放、不位移，136 × 28 pt 点击区域固定。普通反馈为 130 ms，减少动态效果时为 80 ms。其他原生 bordered 按钮继续由平台渲染。QuietPressStyle 在悬停时增加白色 3.5% 底色，按下时透明度为 78%，非减少动态效果时缩放标签；QuietHover 使用黄色 45% 的细描边。按钮禁用始终服从忙碌、路线、设备与会话条件。底部不显示常驻提示文字与「本机处理」标注；操作期间保留进度与取消，错误与会话恢复仍使用原有界面。检查环境按钮继续作为操作入口。顶部应用名称 Bifrost 使用 Josefin Sans Light、15 pt 和 0.8 pt 字间距，与界面英文保持一致。

### Inputs / Fields

`LatinInput` 持续使用同一个 NSTextView 和 TextKit 布局绘制聚焦与未聚焦文字；保留光标、选择、撤销、Tab / Shift+Tab 切换和 Enter 失焦。黄色选区透明度为 28%，光标黄色。输入为单行，不接受换行或制表符，不开启自动引号、破折号或拼写替换。

InputFeedback 默认黄色边界透明度 48%、线宽 0.8 pt；聚焦时黄色实线 1.4 pt 和黄色 3.5% 底色；错误使用语义橙色。坐标输入静止边界复用 separator。输入事务禁用继承动画，不能通过聚焦时的位置补偿修字形。

时长支持分:秒或总秒数；配速支持每公里分:秒，秒数小于 60。有效输入双向更新，配速草稿保持可编辑；无效草稿不显示旧计算结果，换算时长须在 1 秒至 24 小时内。重置、导入与切换路线清除旧草稿；空路线禁用两字段。验证错误用文字说明，并禁用开始。

### Navigation

图标导航共用稳定几何，选中图标黄色并有淡黄色底板，未选为灰绿；有完整 help 与 accessibilityLabel，并以 `.isSelected` 无障碍 trait 表达当前入口。设备选择仍为原生菜单；设备文字与刷新入口持续保留在顶部栏。不要只靠图形猜入口用途。

### Cards / Containers

AppSection 用极淡白底、细边界和小圆角，不复用旧版白色大卡片。菜单、删除确认、路线计划完成提示、退出或关闭会话确认，以及 NSOpenPanel / NSSavePanel 保持原生。错误条文字高度在 20–80 pt 内调节，长文本可滚动；关闭按钮保留无障碍名称。

### Route Library Row

路线名最多两行，距离用 Latin 混排；选中行有黄色细描边、极淡底色与 `.isSelected` 无障碍 trait。整行管理悬停（包括右侧省略号），选用按钮关闭额外悬停底色，避免左半行重复叠色。省略号仍为独立原生菜单，提供选用、重命名和删除；删除进入原生确认。重命名使用深色原生 sheet，沿用混排字体与金色强调，默认聚焦名称输入框；支持 Return 保存、Escape 取消，空名称或超过 80 字符时禁用保存并就地提示。仅原子写入路线目录中的显示名称，轨迹副本、导入身份和当前配速不变。

### Route Preview & Session

画布是无地图底图的路线形状预览，带经纬轴、弱网格、黄色轨迹和起终文字；跨日期变更线的路线保持连续投影。运行时纸白点标为「计划位置」；计划进度每秒更新。路线页不再显示独立路线会话栏。底部参数区保持 538 pt，右侧按钮位置与 112 × 36 pt label 框保持不变；中间弹性空间为内联进度，两侧各留 24 pt。点击开始后内联进度以 240 ms 透明度淡入，原位置的按钮切换为「停止并清除」并换为停止图标；清除成功后进度淡出并恢复开始按钮。减少动态效果时使用 80 ms 透明度变化，不移动参数、文字基线或点击区域。启动期间显示「正在准备回放…」与不定进度条，按钮在发送期间禁用；接收成功后显示「回放进度」、百分比、进度条及已用 / 总用时（13 pt，间距 7 pt）。清除期间沿用同一个确定型 ProgressView，冻结发起清除时的计划进度及用时，仅把标题原位改为「正在清除…」，不切换系统不定进度条、不伪造清除百分比。标题行20pt、条高6pt、用时行20pt、两处行距各7pt，使混排文字变化也不会移动条形；成功后才淡出。不重复显示底部操作提示条。请求失败或恢复后的不确定会话在内联区域显示待确认与重试说明，仍可通过原按钮清除，不能显示虚假进度。切换到其他页面后保留全局会话状态和清除入口。计划估算含义通过悬浮说明与无障碍标签读取。固定定位会话维持原有界面。

隔离验证脚本输出视觉证据到 `.build/ui-checks/evidence/`，覆盖 20 个隔离视图状态（含紧凑窗口、空态、非法输入、错误、长名称、跨日期变更线、计划会话与不确定会话）。这是应用自身视图导出范围，不表示已对设备执行回放或验证定位恢复。预览动效证据与说明在 `../design/ui-v5/MOTION.md`。

## Do's and Don'ts

### Do:
- **Do** 使用 ConsoleType 与 TypeText，保留中西文分段和 Light 字重。
- **Do** 保留原生菜单、确认框、文件选择器及键盘操作。
- **Do** 用文字补充设备连接、错误、计划进度和选择状态。
- **Do** 保持真实空态、错误态、禁用条件、未确认会话与计划估算提示。
- **Do** 复用 LatinInput，在聚焦前后保持同一 TextKit 布局与文字位置。

### Don't:
- **Don't** 把计划轨迹、计划位置或计划完成当作手机实测结果。
- **Don't** 恢复旧蓝绿浅色面板体系，或将 App 图标渐变扩展为工作区底色。
- **Don't** 给输入数值添加滚动、弹跳、聚焦位置补偿或继承的几何动画。
- **Don't** 将原生菜单、警告框和文件面板伪装成已完成自绘的组件。
- **Don't** 将隔离状态导出视为设备回放、恢复定位或全组合兼容性验收。

### Application Icon Colorway

应用图标保留原有双回环轮廓和渐变，底色采用石墨黑，线条从深暖金经暖黄渐变到浅金。源图为 `Resources/AppIconSource.png`，原稿与生成说明保存在 `../design/icon-graphite-gold/`。导出仍沿用 Icon.swift 的原有留白、圆角和全尺寸 ICNS 规则。原生资源命名为 AppIconGold.icns，窗口和 Dock 启动时从应用包直接加载当前资源，避免旧颜色缓存。

### Product Name

应用显示名称、窗口、菜单和导出文件统一使用 Bifrost。原生应用为 Bifrost.app，可执行文件为 Bifrost。Bundle ID 和 Application Support/LocationConsole 数据目录沿用既有标识，保证已保存路线、设置和未清除记录继续可读。
