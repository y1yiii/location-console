import SwiftUI
import AppKit

struct AppSection<Content:View>:View {
    let title:String
    let content:Content
    init(_ title:String,@ViewBuilder content:()->Content) {self.title=title;self.content=content()}
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            TypeText(title,size:ConsoleType.section)
            content
        }.padding(20).frame(maxWidth:.infinity,alignment:.leading)
            .background(Color.white.opacity(0.025),in:RoundedRectangle(cornerRadius:8))
            .overlay(RoundedRectangle(cornerRadius:8).stroke(separator,lineWidth:0.7))
    }
}

struct DeviceSummary:View {
    @MotionPreference private var reduced
    @EnvironmentObject var model:AppModel
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            if let phone=model.selectedPhone {
                TypeText("\(phone.name) · \(phone.model) · iOS \(phone.version)",size:ConsoleType.item)
                TypeText("\(model.deviceConnectionLabel) · 开发者模式：\(phone.developerMode)",size:ConsoleType.body).foregroundStyle(dim)
                if phone.usbConnected && !phone.developerChannelConnected {
                    TypeText("USB 已连接，开发通道将在执行操作时建立",size:ConsoleType.small).foregroundStyle(dim)
                }
            } else {
                TypeText("尚未选择 iPhone",size:ConsoleType.item)
            }
            TypeText("USB 连接 → 解锁 → 信任 Mac → 开启开发者模式",size:ConsoleType.body).foregroundStyle(dim)
            HStack(spacing:18) {
                Button {Task {await model.refresh()}} label:{TypeText("刷新设备")}.disabled(!model.canRefresh)
                Button {ConsoleMotion.perform(reduced) {model.page = .setup}} label:{TypeText("环境与设备准备")}
                if model.simulation == nil {
                    Button {Task {await model.clear()}} label:{TypeText("清除所选设备定位")}
                        .disabled(model.busy || model.selectedPhone == nil)
                }
            }.buttonStyle(.bordered)
        }
    }
}

struct HomePanel:View {
    @EnvironmentObject var model:AppModel
    @MotionPreference private var reduced
    var body:some View {
        VStack(alignment:.leading,spacing:22) {
            TypeText("控制台",size:ConsoleType.page)
            AppSection("当前设备") {DeviceSummary()}
            AppSection("定位方式") {
                HStack(spacing:18) {
                    Button {ConsoleMotion.perform(reduced) {model.page = .route}} label:{TypeText("路线回放",size:ConsoleType.item)}
                    Button {ConsoleMotion.perform(reduced) {model.page = .coordinate}} label:{TypeText("固定定位",size:ConsoleType.item)}
                }.buttonStyle(.bordered)
                TypeText("\(model.savedRoutes.count) 条路线保存在本机",size:ConsoleType.body).foregroundStyle(dim)
                TypeText("使用完毕停止并清除，并在手机确认真实位置恢复。",size:ConsoleType.body).foregroundStyle(dim)
            }
        }
    }
}

struct EnvironmentPanel:View {
    @EnvironmentObject var model:AppModel
    var body:some View {
        VStack(alignment:.leading,spacing:22) {
            HStack {
                TypeText("环境检查",size:ConsoleType.page)
                Spacer()
                Button {Task {await model.prepare()}} label:{TypeText(model.isCheckingEnvironment ? "检查中…":"检查环境与设备",size:ConsoleType.item)}
                    .buttonStyle(.borderedProminent).disabled(model.busy)
            }
            AppSection("本机与 Xcode") {
                HStack(spacing:12) {
                    LatinInput(text:$model.xcodePath,size:ConsoleType.body,placeholder:"/Applications/Xcode.app",label:"Xcode 路径")
                        .frame(height:28).padding(.horizontal,10)
                        .background(Color.white.opacity(0.04),in:RoundedRectangle(cornerRadius:5))
                        .overlay(RoundedRectangle(cornerRadius:5).stroke(separator))
                        .disabled(model.busy || model.simulation != nil)
                    Button {model.selectXcode()} label:{TypeText("选择 Xcode…")}.disabled(model.busy || model.simulation != nil)
                }
                HStack(spacing:18) {
                    Button {model.openXcode()} label:{TypeText("打开 Xcode")}
                        .disabled((try? DeviceService.developerDirectory(model.xcodePath)) == nil)
                    Link(destination:URL(string:"https://developer.apple.com/xcode/")!) {TypeText("获取 Xcode")}
                    Button {model.exportEnvironmentReport()} label:{TypeText("导出环境报告")}.disabled(model.busy)
                }.buttonStyle(.bordered)
                if let report=model.environmentReport {
                    ForEach(report.checks) {AppCheckRow(check:$0)}
                    TypeText("检查于 \(report.checkedAt.formatted(date:.abbreviated,time:.shortened))；接口可用不代表所有设备组合均已验证。",size:ConsoleType.small).foregroundStyle(dim)
                } else {
                    TypeText(model.isCheckingEnvironment ? "正在读取本机环境…":"尚未检查。检查仅读取本机工具与设备信息，不会开始模拟。",size:ConsoleType.body).foregroundStyle(dim)
                }
            }
            AppSection("连接与准备 iPhone") {
                AppCheckRow(check:model.phoneCheck)
                DeviceSummary()
                Link(destination:URL(string:"https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device")!) {TypeText("Apple 开发者模式说明",size:ConsoleType.small)}
            }
        }
    }
}

struct AppCheckRow:View {
    let check:SetupCheck
    var body:some View {
        HStack(alignment:.top,spacing:12) {
            ConsoleIcon(glyph:check.status == .passed ? .environment:.warning,size:19)
                .foregroundStyle(check.status == .passed ? gold:(check.status == .needsAction ? .orange:dim))
            VStack(alignment:.leading,spacing:6) {
                TypeText(check.title,size:ConsoleType.item)
                TypeText(check.detail,size:ConsoleType.body).foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

struct LogsPanel:View {
    @EnvironmentObject var model:AppModel
    var body:some View {
        VStack(alignment:.leading,spacing:22) {
            HStack {
                TypeText("运行日志",size:ConsoleType.page)
                Spacer()
                Button {model.exportLogs()} label:{TypeText("导出日志")}.buttonStyle(.bordered)
            }
            TypeText("日志可能含设备名称与坐标，分享前请检查。",size:ConsoleType.small).foregroundStyle(dim)
            if model.logs.isEmpty {TypeText("暂无运行日志",size:ConsoleType.body).foregroundStyle(dim)}
            else {TypeText(model.logs.reversed().joined(separator:"\n\n"),size:ConsoleType.small).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}
        }
    }
}

struct HelpPanel:View {
    @EnvironmentObject var model:AppModel
    var body:some View {
        VStack(alignment:.leading,spacing:22) {
            TypeText("帮助与设置",size:ConsoleType.page)
            AppSection("连接与使用") {
                TypeText("需要兼容的完整 Xcode。打开 Xcode 完成许可与组件准备，再连接、解锁和信任 iPhone，并开启开发者模式。",size:ConsoleType.body).foregroundStyle(dim)
                TypeText("路线播放一次，到达后保持终点。时长可输入分:秒或总秒数；配速为每公里分:秒，修改任一项会更新另一项。",size:ConsoleType.body).foregroundStyle(dim)
                TypeText("进度与位置按计划估算。结束后停止并清除，并在手机地图确认真实位置恢复；退出或拔线不保证恢复。",size:ConsoleType.body).foregroundStyle(dim)
                TypeText("第三方 App 是否认可轨迹取决于其规则，软件模拟来源标记仍存在。",size:ConsoleType.body).foregroundStyle(dim)
                HStack(spacing:18) {
                    Button {model.openDocumentation()} label:{TypeText("完整使用说明")}
                    Link(destination:URL(string:"https://gpx.studio/zh/app")!) {TypeText("绘制 GPX 路线")}
                    Button {NSWorkspace.shared.open(DeviceService.support)} label:{TypeText("打开数据目录")}
                }.buttonStyle(.bordered)
            }
            TypeText("\(AppIdentity.name) \(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "") · Apple Silicon",size:ConsoleType.small).foregroundStyle(dim)
            TypeText("路线、日志和会话保存在本机；导出环境报告不包含路线坐标、设备名称或设备标识。",size:ConsoleType.small).foregroundStyle(dim)
        }
    }
}

struct SessionStrip:View {
    @EnvironmentObject var model:AppModel
    var body:some View {
        if let session=model.simulation {
            if model.isPreparingRoute {
                HStack(spacing:10) {
                    ProgressView().controlSize(.small).frame(width:16)
                    TypeText("正在准备回放…",size:ConsoleType.small)
                    Spacer(minLength:0)
                }.foregroundStyle(dim).frame(minHeight:32)
                    .padding(.horizontal,26).padding(.vertical,12)
                    .background(gold.opacity(0.035)).overlay(alignment:.top) {Rectangle().fill(separator).frame(height:1)}
            } else if session.kind == "route", !model.uncertain, let duration=session.duration, duration > 0 {
                HStack(spacing:24) {
                    TimelineView(.periodic(from:.now,by:1)) {context in
                        let elapsed=max(0,context.date.timeIntervalSince(session.started))
                        let progress=min(1,elapsed/duration)
                        VStack(alignment:.leading,spacing:7) {
                            HStack(spacing:8) {
                                TypeText("回放进度",size:ConsoleType.small)
                                TypeText("\(Int(progress*100))%",size:ConsoleType.small)
                                Spacer(minLength:12)
                                TypeText("\(clockString(min(elapsed,duration))) / \(clockString(duration))",size:ConsoleType.small)
                                    .foregroundStyle(dim)
                            }
                            ProgressView(value:progress).progressViewStyle(.linear).tint(gold)
                                .accessibilityLabel("路线计划进度")
                                .accessibilityValue("\(Int(progress*100))%，\(clockString(min(elapsed,duration))) / \(clockString(duration))")
                        }.help("按计划估算的回放进度，不代表手机实际位置")
                    }.frame(maxWidth:.infinity)
                    clearButton
                }.padding(.horizontal,26).padding(.vertical,12)
                    .background(gold.opacity(0.035)).overlay(alignment:.top) {Rectangle().fill(separator).frame(height:1)}
            } else {
            VStack(alignment:.leading,spacing:10) {
                HStack(spacing:18) {
                    VStack(alignment:.leading,spacing:5) {
                        TypeText(model.uncertain ? "模拟状态待确认":(session.kind == "route" ? "路线回放会话":"固定定位会话"),size:ConsoleType.item)
                            .foregroundStyle(model.uncertain ? .orange:gold)
                        TypeText("\(session.title) · \(session.deviceName)",size:ConsoleType.small).foregroundStyle(dim).lineLimit(1)
                    }.frame(maxWidth:260,alignment:.leading)
                    if let duration=session.duration,duration > 0,!model.uncertain {
                        TimelineView(.periodic(from:.now,by:1)) {context in
                            let elapsed=max(0,context.date.timeIntervalSince(session.started))
                            let progress=min(1,elapsed/duration)
                            VStack(alignment:.leading,spacing:7) {
                                TypeText(progress >= 1 ? "已完成（按计划）":"计划进度 \(Int(progress*100))%",size:ConsoleType.small)
                                ProgressView(value:progress).progressViewStyle(.linear).tint(gold)
                                TypeText("\(clockString(min(elapsed,duration))) / \(clockString(duration))",size:ConsoleType.small).foregroundStyle(dim)
                            }
                        }.frame(maxWidth:.infinity)
                    } else {
                        TypeText(model.uncertain ? "请连接原设备并清除模拟":"正在保持固定位置",size:ConsoleType.body).foregroundStyle(dim).frame(maxWidth:.infinity,alignment:.leading)
                    }
                    clearButton
                }
                TypeText("计划进度不代表手机实际位置；清除后仍需在手机地图确认恢复。",size:ConsoleType.caption).foregroundStyle(dim)
            }.padding(.horizontal,26).padding(.vertical,12)
                .background(gold.opacity(0.035)).overlay(alignment:.top) {Rectangle().fill(separator).frame(height:1)}
            }
        }
    }
    private var clearButton:some View {
        Button {Task {await model.clear()}} label:{HStack{ConsoleIcon(glyph:.stop,size:17);TypeText("停止并清除",size:ConsoleType.item)}}
            .buttonStyle(.bordered).tint(.orange).disabled(model.busy)
    }
}

struct AppErrorBanner:View {
    @EnvironmentObject var model:AppModel
    @State private var height:CGFloat=20
    var body:some View {
        if let error=model.error {
            HStack(alignment:.top,spacing:10) {
                ConsoleIcon(glyph:.warning,size:18).foregroundStyle(.orange)
                ScrollView {
                    TypeText(error,size:ConsoleType.body).textSelection(.enabled)
                        .frame(maxWidth:.infinity,alignment:.leading).fixedSize(horizontal:false,vertical:true)
                        .background(GeometryReader {g in Color.clear.preference(key:AppErrorHeight.self,value:g.size.height)})
                }.frame(height:min(80,max(20,height)))
                    .onPreferenceChange(AppErrorHeight.self) {height=$0}
                Button {model.error=nil} label:{ConsoleIcon(glyph:.close,size:17)}
                    .buttonStyle(QuietPressStyle()).accessibilityLabel("关闭错误提示")
            }.padding(12).background(Color.orange.opacity(0.07))
        }
    }
}
private struct AppErrorHeight:PreferenceKey {
    static let defaultValue:CGFloat=20
    static func reduce(value:inout CGFloat,nextValue:()->CGFloat) {value=max(value,nextValue())}
}
