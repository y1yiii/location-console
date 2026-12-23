import SwiftUI

struct RoutePlaybackProgress:View {
    let session:Simulation
    @EnvironmentObject private var model:AppModel

    var body:some View {
        Group {
            if model.isPreparingRoute {
                pending("正在准备回放…")
            } else if model.isClearingSimulation {
                pending("正在清除…")
            } else if model.busy && !model.isChangingRoutePlayback {
                pending(model.operation)
            } else if model.uncertain && !model.isChangingRoutePlayback {
                VStack(alignment:.leading,spacing:7) {
                    TypeText("模拟状态待确认",size:ConsoleType.small).foregroundStyle(.orange)
                    TypeText("请停止并清除后重试",size:ConsoleType.label).foregroundStyle(dim)
                }
            } else if let duration=session.duration,duration > 0 {
                TimelineView(.periodic(from:.now,by:1)) {context in
                    let elapsed=session.elapsed(at:context.date)
                    let progress=min(1,elapsed/duration)
                    VStack(alignment:.leading,spacing:7) {
                        HStack(spacing:8) {
                            TypeText(session.isPaused ? "已暂停":"回放进度",size:ConsoleType.small)
                            TypeText("\(Int(progress*100))%",size:ConsoleType.small)
                            Spacer(minLength:0)
                        }
                        ProgressView(value:progress).progressViewStyle(.linear).tint(gold)
                            .accessibilityLabel("路线计划进度")
                            .accessibilityValue("\(Int(progress*100))%")
                        TypeText("\(clockString(min(elapsed,duration))) / \(clockString(duration))",size:ConsoleType.small)
                            .foregroundStyle(dim)
                    }.help("按计划估算的回放进度，不代表手机实际位置")
                }
            } else {
                TypeText("模拟状态待确认",size:ConsoleType.small).foregroundStyle(.orange)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }

    private func pending(_ title:String)->some View {
        VStack(alignment:.leading,spacing:7) {
            TypeText(title,size:ConsoleType.small).foregroundStyle(dim)
            ProgressView().progressViewStyle(.linear).tint(gold)
                .accessibilityLabel(title)
        }
    }
}
