# Windows 原生路线与速度能力研究

更新：2026-12-21。结论：已有跨平台原生路线实现，不能把 DVT 测得的无效速度推广成 Windows 平台不支持速度。当前 Windows / iOS 27.3 真机记录已确认原生移动段提供有效系统速度，完整合成路线约 120 秒到达终点，清除后出现非模拟定位；速度精度仍无效，非模拟样本精度较粗，不能推定其它设备版本全部通过。

0.2.0 完整路线测试同时发现：到达终点后坐标静止，系统速度仍保留 2.5 m/s。0.2.1 在原生请求确认后等待计划时长及 1 秒终点采样窗口，再由工作线程自动清除，恢复真实定位，不保持模拟终点。清除成功后才移除恢复记录；清除失败、回复丢失、进程异常或本地恢复文件移除失败时保留恢复要求。父进程等待菜单输入不影响自动清除，下一次输入时先处理已到达事件再导出报告。此修正已增加离线状态机回归测试，真机新行为仍待验收。DVT 对照及固定位置测试不自动结束。

用户原始 JSON 和 CSV 只保留本机，不附在公共仓库。

## 已有证据

当前 Bifrost Mac 源码通过 devicectl route 发送原生路线 JSON，包含 mode、interval、speed 和 waypoints。Xcode 27.3 的本机帮助确认 route 的 speed 单位为 m/s，支持 interval / distance 更新模式。历史验证记录在 COMPATIBILITY.md；不是本次 Windows 测量的替代证据。

现有 Windows DVT 实验完成 120 秒坐标回放。手机 CSV 的 239 条记录中，speed 与 speedAccuracy 均为 -1，移动阶段推算速度约 2.49 m/s。这个结果确认坐标移动成功，未确认有效系统速度；原始用户日志仅保留本机，不放入公共仓库。

## 现成实现的核对结果

| 项目 | 核对到的实现 | 能说明什么 |
|---|---|---|
| go-ios v1.3.2 的 DVT LocationSimulation | StartSimulateLocation 只接收经纬度 | 不能通过修改主机速度计算，直接补出系统 speed 字段 |
| pymobiledevice3 v11.78.1 CoreDevice LocationService | 仅公开 available_location_scenarios | 升级到这个版本并不自动获得完整原生路线能力 |
| changemylocation，6fe86537345c49b5c17db916baba01e912ba1586 | Windows 与 Mac 共用引擎；play_route 发送 waypoints、speed、pacing 给 CoreDevice locationservice | 存在跨平台、显式带速度的原生路线请求实现；源码不是本机 speed 测量证明 |
| rxctools，65204308e8b0144e5183ce300ec476be9cc22a2e | CoreDevice location set / clear；带 action 的请求使用 DDI 功能协议版本 2 | 可交叉核对动作标识和请求格式，不代表已经在 Bifrost 上验收 |

研究来源：

- [go-ios DVT 定位服务](https://github.com/danielpaulus/go-ios/blob/v1.3.2/ios/instruments/location_simulation.go)。
- [pymobiledevice3 LocationService](https://github.com/doronz88/pymobiledevice3/blob/v11.78.1/pymobiledevice3/remote/core_device/location_service.py)。
- [changemylocation 原生路线实现](https://github.com/meekwilliam/changemylocation/blob/6fe86537345c49b5c17db916baba01e912ba1586/core/src/lib.rs)。
- [rxctools CoreDevice 请求](https://github.com/software-mansion-labs/rxctools/blob/65204308e8b0144e5183ce300ec476be9cc22a2e/src/xpc.rs)。

## 实验实现

保留 go-ios 已连通的 USB、已配对设备连接、用户态隧道与 RSD 处理，增加独立的 CoreDevice locationservice 调用。没有重做加密、配对机制或系统驱动，也不引入 pymobiledevice3 的 Python 运行环境。

原生入口一次提交 300 米合成路线，speed=2.5 m/s，distance pacing=1.25 m；手机执行路线，主机只监视计划耗时。固定位置、原生路线、清除分别使用对应动作。连接阶段先读取可用场景，不发送定位。无法确认的返回按失败处理，不回退到 DVT。

恢复记录同时保存后端类型，重开后用原后端清除。原生模拟可能在主机断连后继续，退出时尝试清除，失败则保留恢复记录。旧版本工具不认识原生后端，实验会话必须先在 0.2.0 中清除，不能用旧版本的清除成功来替代。

公开请求格式的参考实现为 MIT；适配的请求定义保留相应许可与固定版本来源，见 [COREDEVICE-NOTICES.md](../windows-probe/COREDEVICE-NOTICES.md)。这只记录实现来源，不替代所有依赖的分发审查。

## 下一轮验收

使用原生入口运行同一条 120 秒路线，并记录手机 CSV。分别核对：

1. 手机能否接受原生路线、到达终点，轨迹是否连续。
2. speed 是否仍为 -1，还是接近 2.5 m/s；同时保留 speedAccuracy，不能因 speed 非负就声称精度有效。
3. 清除成功后继续记录数秒，确认真实位置恢复，而不是只依赖主机回执。
4. 超时、拔线与恢复记录的实际行为。

原生接口请求通过、离线测试通过、Windows 编译通过与手机 speed 有效是四种不同的结论。只有新的真机数据能确认速度问题是否解决。
