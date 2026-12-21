# Bifrost Windows 开发与验证计划

状态：2026-12-21，当前 Windows / iOS 27.3 已实测原生路线、有效系统速度、完整终点和完成后自动清除，并在后续收到非模拟定位。速度精度、精确位置恢复、异常拔线与长时回放仍需验收。Windows 图形客户端第一版在 [windows-app](../windows-app/README.md) 实现与构建中，现有 macOS 构建 33 保持为行为与设计对照。

设备验证工具位于 [windows-probe/](../windows-probe/README.md)，使用固定版本 go-ios 的库 API，构建为独立可执行文件。Windows 原生构建由 [Bifrost Windows probe 工作流](../.github/workflows/windows-probe.yml) 完成。首轮工具收敛为 iOS 17.5+ 用户态连接；DVT 对照模式的路线和清除使用同一会话，避免旧版 GPX / resetlocation 命令路径的差异。0.2.0 增加一次提交路线和 speed 的 CoreDevice 实验后端，当前设备已测得有效移动速度；0.2.1 增加原生路线完成后自动清除，修正终点静止时保留移动速度的问题，修正后真机行为仍待验证。详见 [速度能力研究](WINDOWS-SPEED-RESEARCH.md)。

## 协作方式

开发工作在当前 Mac 的 Codex 中完成。Windows 测试机不要求安装 Codex、Node.js、Go 或 Rust；测试工具应随包携带所需运行组件，首次连接所需的 Apple 设备支持组件另按实际验证结果说明。

维护者负责代码、依赖版本锁定、GitHub Windows 构建、自动检查、测试包、诊断报告分析与修复。使用者在 Windows 上连接 iPhone、完成系统信任与必要的交互、运行测试包，并把结果带回当前聊天。设备操作应有明确的开始与停止入口。

建议循环：Mac 修改 → Windows CI 构建 → 下载带提交号的测试包 → Windows 实机验证 → 返回报告 → Mac 修复。CI 用于编译、自动检查与打包；云端编译机器不能代替本地 USB iPhone 验证。

## 开发边界

- 初始验证目标为 Windows 11 x64、USB、单台 iPhone；记录实际 Windows、iOS 与设备后端版本，再确定支持范围。
- 保留现有 Mac 客户端及 devicectl 后端。Windows 工作使用独立分支与目录，分平台输出安装包。
- Windows 首版采用 Tauri 2 + TypeScript，沿用 Go 子进程的 USB/CoreDevice 连接、恢复记录和自动清除，通过受限标准输入/输出 IPC 对接，不开放任意 shell 命令。
- 新前端继承 DESIGN.md 的配色、字体、图标、布局和交互约定。SwiftUI/AppKit 代码不直接作为 Windows 界面实现。
- 路线与会话定义独立于具体设备工具。设备层报告实际能力与状态，不把“命令已发送”“设备已接受”“手机已到达”混成同一个结果。

## 阶段 1：设备能力验证工具

先做独立工具，覆盖环境诊断、列举设备、固定位置、路线回放、停止并清除。优先验证 go-ios，遇到明确的能力缺口再与 pymobiledevice3 对照；记录所选版本、依赖、分发许可和连接前提，暂不锁定最终后端。

在 Mac 上先检验候选后端的回放行为，再尽早生成 Windows 测试包验证 USB、驱动与运行环境。Mac 成功不构成 Windows 通过。

以同一台 iPhone、相同合成路线与时长，对比当前 Bifrost 和候选后端。短路线可采用约 300 米 / 120 秒，目标平均速度约 2.5 m/s。使用现有 iPhone 定位诊断 App 记录位置时间、回调间隔、系统 speed / speedAccuracy 与坐标推算速度。系统速度和推算速度分别报告；无效速度保留为无效，不用推算值替换。

验证内容：

1. 设备解锁、信任、发现、配对、准备和重新连接。
2. 短路线重复回放，观察开始、坐标连续性、速度、计划结束及终点行为。
3. 中途停止、正常结束后清除，确认手机恢复真实位置；命令成功不等同于真实位置已恢复。
4. 拔线、子进程失败、关闭应用和重新启动后的状态恢复；无法确认时保留明确的未确认状态与恢复入口。
5. 短路线通过后，再做较长时间回放与休眠/唤醒检查。

产出：版本固定的测试包、Mac 对照记录、Windows 实机报告、功能差异与后端选择结论。速度或清除表现存在关键缺口时，先报告差异，再决定是否进入完整客户端开发。

## 阶段 2：Windows 构建与测试交接

- 使用 GitHub Actions Windows runner 编译、执行无设备检查并上传测试产物；工作流明确选择 runner、依赖与构建版本。
- 每份测试包包含应用/工具、使用说明、版本与提交号、依赖说明、校验和及诊断导出入口。用户无需编译源码。
- 第一轮操作只需：解压 → 运行 → 检查环境 → 按说明测试 → 导出报告。
- 报告默认包含系统版本、架构、组件可用性、工具版本、错误类别与步骤结果。设备标识、个人路线和配对材料不进入默认报告，不自动上传。
- 诊断 App 的位置 CSV 是可选、单独的测量材料；常规测试使用合成路线。公共构建产物不包含真机日志。
- CI 通过只说明对应自动检查通过。报告中分别标记编译通过、无设备检查通过和 Windows 真机通过。

## 阶段 3：完整客户端

设备验证通过后，实现路线导入、路线库、重命名、参数联动、固定位置、内联进度、停止并清除、环境检查与错误恢复。为跨平台计算规则和存储定义共用测试样例，核对 Unicode 名称、时长、距离和数据格式兼容性。

通过独立设备进程对接系统功能，界面不直接拼装任意命令。长时间回放需要确认进程生命周期、取消、超时及退出后的清除路径。

## 阶段 4：发布验收

在 Windows 实机检查首次安装、设备支持组件、权限、中文目录、显示缩放、字体、交互、休眠、重新启动与卸载。只声明已完成验证的系统与设备组合。安装包签名与分发形式在此阶段确定。

## 当前 Mac 环境观察

2026-12-19：PATH 中可找到 Rust / Cargo、Python 3、Git；未找到 Node.js / npm 与 Go。第一阶段已在工作区的 build/tooling 下准备校验过的 Go 1.27.5 SDK 与隔离依赖缓存，不修改全局 PATH。当前工具无需 Node.js。离线检查和构建不向手机发送定位命令；真机定位测试由运行工具时的明确开始操作触发。

## 参考

- [Tauri Windows 安装包](https://v2.tauri.app/distribute/windows-installer/)：Windows 原生构建与 CI 优先于 Mac 交叉编译。
- [Tauri 外部程序打包](https://v2.tauri.app/develop/sidecar/)：可随应用提供独立设备程序。
- [GitHub Actions 运行环境](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)。
- [下载工作流构建产物](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/download-workflow-artifacts)。
- [go-ios](https://github.com/danielpaulus/go-ios)。
- [pymobiledevice3](https://github.com/doronz88/pymobiledevice3)。
