# Windows 首版界面

访问模式：Operate。面向同一位日常使用 Bifrost 的维护者，在 Windows 上导入 GPX、调整时长或配速、选择 USB iPhone、启动与清除回放。

## Direction contract

THESIS：把已验证的设备控制变成可操作的桌面工作台；沿用现有 Mac 版组成，不另做展示网站。

OWN-WORLD：继承 DESIGN.md 的石墨黑、黄色、淡黄色和浅白文字，霞鹜文楷 Light 承载中文，Josefin Sans 300 承载数字和英文。保留原有渐变图标。

STORY：左侧选路线，中部查看真实导入的轨迹，下方编辑时长和配速；标题栏下方检查设备，右下执行回放或停止清除。无设备时如实展示未连接。

FIRST VIEWPORT：44px 自定义标题栏、44px 独立设备工具行、64px 导航、220px 路线库、居中的路线预览、底部参数与操作区域。标识距左边 12px，窗口按钮独立靠右。回放时参数与按钮之间出现计划进度，不增加独立会话卡片。

FORM：seed: none (pinned)。用户此前确认“沿用现有 Mac 版的配色、字体和布局”，并要求“做吧”。导航、固定定位、环境与日志沿用同一系统；浏览器预览明确区分模拟演示与真实设备控制。

FINISH：unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance

## 实现与验证边界

Tauri 2 负责窗口与原生文件选择；Go 子进程沿用已测 USB/CoreDevice 连接、显式开始、持久恢复记录和完成后自动清除。界面不获得任意 shell 执行权。路线在本机保存；不向远程地图上传轨迹。

首版交付独立 Windows 安装包与校验和。Mac 保留原 SwiftUI 客户端；本地浏览器用于交互与布局验证。Windows USB 真机、异常拔线与长时回放仍需 Windows 实机验收。进度是计划计时，不能视为手机实测。

## 首版实现与检查

已实现 GPX 导入与离线轨迹、路线库重命名/删除、时长与配速编辑、固定定位、计划进度、环境准备、停止及完成后清除、恢复记录和诊断导出。保持现有 DESIGN.md，不更换全局视觉系统。图标来源见 `windows-app/src-tauri/icons/PROVENANCE.md`。

本地检查：TypeScript 编译及参数/地理换算测试、Go 竞态回归、Rust 编译检查、真实子进程 IPC 的导入/读取/报告/退出检查。Chromium 在 1280×800 与 1080×700 下检查焦点与黄色光标、非法草稿失焦保留、重置状态、重命名、GPX 导入、进度、固定位置操作、空态和错误态。浏览器只使用明确标注的合成数据，不控制手机。

独立界面审查提出三项修正：非法参数状态、轨迹经纬刻度及起终标记、辅助页标题字体。复审结果 `ship`，三项均 resolved；结论仅覆盖该修正范围，不等同于 Windows GUI USB 验收。上下文加载器不可执行，检测器没有运行，已按 craft floor 人工审查。

Windows 首个安装包构建通过：[构建 50745662715](https://github.com/y1yiii/location-console/actions/runs/50745662715)。之后补充了后台窗口隐藏与完成后连接交接；交付包以最终提交的构建清单和对应 CI 结果为准。尚需 Windows 安装、原生窗口、USB 图形操作、异常恢复及长时运行实机验证。

## 0.1.1 用户修正 · 2026-12-22

用户最终确认使用自定义标题栏，而非仅删除页内标识。Bifrost 标识移到最左侧，仅保留 12px 边距；iPhone 连接区独立放在标题栏下方靠左的设备工具行，窗口控制单独放在右上角。保留拖动、双击最大化和最小化/还原/关闭，关闭仍走后台清除逻辑。沿用既有配色与字体，不替换 DESIGN.md。

Windows 图标增加真实透明圆角，保留原渐变。新增基于后台完成/清除事件的持续提示，分别显示清除中、清除成功和未确认；不按前端进度条自行宣称手机已到达。

本次本地 TypeScript 编译、6 项模型/完成状态测试、Go 测试及 Rust 检查通过。Chromium 在 1280×800 和 1080×700 验证独立设备行、12px 标识边距、完成提示保留/关闭/去重和手动停止区分；窗口 API 调用路由使用隔离模拟。独立复审结果 `ship`，范围仅为本次扩展及浏览器证据；Windows 实机拖动、双击最大化、还原和关闭清除仍待验收。已对照现有 DESIGN.md 保持全局配色、字体和组件，不修改其文件。
