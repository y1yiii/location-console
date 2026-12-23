import SwiftUI
import AppKit

// Render app-owned views with isolated route storage. Never sends device commands.
@MainActor @main struct UIIntegration {
    static func main() {
        ConsoleFonts.register()
        try! checkRouteRenaming()
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("LocationConsole-UI-"+UUID().uuidString)
        let output=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        try! FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        let store=RouteLibraryStore(root:root)
        var library=try! store.load()
        for (index,name) in ["湖畔晨跑","公园慢行"].enumerated() {
            let points=(0...160).map {i -> Point in
                let t=Double(i)/160 * .pi*2
                return Point(latitude:30+sin(t)*0.005+sin(t*3)*0.0007,longitude:120+cos(t)*(0.008+Double(index)*0.001)+sin(t*2)*0.002)
            }
            library=try! store.adding(Route(name:name,points:points),to:library)
        }
        let model=AppModel(testDirectory:root)
        let originalRoute=model.route!,originalID=model.selectedRouteID!,originalRoutes=model.savedRoutes
        let catalogURL=root.appendingPathComponent("route-library.json")
        precondition(model.savedRoutes.count == 2 && model.error == nil)
        let catalogBefore=try! Data(contentsOf:catalogURL)
        precondition(try! parsePaceInput("5:30") == 330)
        for value in ["5:60","0:00","5:",":30","1:000","NaN","-1:30","5.5:00"] {precondition((try? parsePaceInput(value)) == nil)}
        model.setPaceInput("5:30")
        precondition(abs(model.duration!-originalRoute.distance/1000*330) <= 0.5)
        precondition(abs(model.speed!-originalRoute.distance/model.duration!*3.6) < 0.000001)
        model.durationText="600"
        precondition(model.paceDraft == nil && model.paceInputText == durationInput(600/originalRoute.distance*1000))
        for value in ["5:","5:60","0:00","99999:59"] {
            model.setPaceInput(value)
            precondition(model.duration == nil && model.speed == nil && model.paceInputInvalid && model.timingInputError != nil)
        }
        model.setPaceInput("6:00");precondition(model.duration != nil && !model.paceInputInvalid)
        model.busy=true;let guarded=model.durationText;model.setPaceInput("7:00");model.resetDuration()
        precondition(model.durationText == guarded)
        model.busy=false;model.resetDuration()
        precondition(model.paceDraft == nil && model.durationText == originalRoute.defaultDurationText)
        precondition(try! Data(contentsOf:catalogURL) == catalogBefore,"Timing edits must not rewrite routes")
        model.setPaceInput("5:");model.selectRoute(originalRoutes[1].id)
        precondition(model.paceDraft == nil && model.durationText == model.route!.defaultDurationText)
        precondition(try! store.load().selectedID == originalRoutes[1].id)
        let recovered=AppModel(testDirectory:root)
        precondition(recovered.route!.name == model.route!.name && recovered.savedRoutes.count == 2)
        model.selectRoute(originalID)
        let session=Simulation(deviceID:"fixture",deviceName:"示例 iPhone",kind:"route",title:originalRoute.name,started:Date().addingTimeInterval(-120),duration:originalRoute.defaultDuration,routePath:nil)
        model.simulation=session;let locked=model.durationText;model.setPaceInput("7:00");model.selectRoute(originalRoutes[1].id)
        precondition(model.durationText == locked && model.selectedRouteID == originalID && !model.canStartRoute)
        model.simulation=nil
        precondition(!model.canStart && !model.canStartRoute,"Offline devices cannot start")
        let readyPhone=Phone(id:"fixture",name:"示例 iPhone",model:"iPhone",version:"18.5",connection:"disconnected",transport:"wired",usbConnected:true,developerMode:"已开启",paired:true)
        let readyReport=SetupReport(xcodePath:model.xcodePath,xcodeVersion:"Xcode fixture",checkedAt:Date(),checks:["host","xcode","firstLaunch","coordinate","route","clear"].map {SetupCheck(id:$0,title:$0,status:.passed,detail:"隔离验证数据")})
        model.phones=[readyPhone];model.selectedID=readyPhone.id;model.deviceSnapshotFresh=true;model.environmentReport=readyReport
        precondition(model.canStart && model.canStartRoute)
        model.deviceSnapshotFresh=false;precondition(!model.canStart)
        model.deviceSnapshotFresh=true;model.environmentReport=nil;precondition(!model.canStart)
        print("PASS: route restoration and persistence; pace grammar, rounding, reciprocal edits, error recovery; busy/session guards; readiness gating. No device command sent.")
        func reset() {
            model.page = .route;model.route=originalRoute;model.savedRoutes=originalRoutes;model.selectedRouteID=originalID
            model.durationText=originalRoute.defaultDurationText;model.simulation=nil;model.uncertain=false;model.error=nil
            model.busy=false;model.isChangingRoutePlayback=false;model.isResumingRoute=false;model.isStartingSimulation=false;model.isClearingSimulation=false;model.phones=[];model.selectedID="";model.deviceSnapshotFresh=true;model.environmentReport=nil
            model.notice="请在「环境检查」查看本机环境和手机开发准备。"
        }
        let desktop=CGSize(width:1360,height:860),compact=CGSize(width:1120,height:700)
        let scenes:[(String,CGSize,()->Void)]=[
            ("route-desktop",desktop,{reset()}),
            ("route-compact",compact,{reset()}),
            ("route-invalid",compact,{reset();model.setPaceInput("5:60")}),
            ("route-empty",compact,{reset();model.savedRoutes=[];model.selectedRouteID=nil;model.route=nil;model.durationText=""}),
            ("route-session",compact,{reset();model.simulation=session}),
            ("route-session-desktop",desktop,{reset();model.simulation=session}),
            ("route-paused",compact,{reset();var paused=session;paused.elapsedBeforePause=120;paused.pausedAt=Date();paused.playbackRoute=originalRoute;model.simulation=paused}),
            ("route-pausing",compact,{reset();model.simulation=session;model.busy=true;model.isChangingRoutePlayback=true;model.uncertain=true;model.operation="正在暂停回放…"}),
            ("route-resuming",compact,{reset();var paused=session;paused.elapsedBeforePause=120;paused.pausedAt=Date();model.simulation=paused;model.busy=true;model.isChangingRoutePlayback=true;model.isResumingRoute=true;model.uncertain=true;model.operation="正在继续回放…"}),
            ("route-complete",compact,{reset();model.simulation=Simulation(deviceID:"fixture",deviceName:"示例 iPhone",kind:"route",title:originalRoute.name,started:Date().addingTimeInterval(-2000),duration:600,routePath:nil)}),
            ("route-starting",compact,{reset();model.simulation=session;model.uncertain=true;model.busy=true;model.isStartingSimulation=true;model.operation="正在向 iPhone 发送模拟请求"}),
            ("route-clearing",compact,{reset();model.simulation=session;model.busy=true;model.isClearingSimulation=true;model.operation="正在清除模拟定位"}),
            ("route-uncertain",compact,{reset();model.simulation=session;model.uncertain=true}),
            ("route-session-setup",compact,{reset();model.page = .setup;model.simulation=session}),
            ("coordinate",compact,{reset();model.page = .coordinate;model.latitude="30.123456";model.longitude="120.123456"}),
            ("home",compact,{reset();model.page = .home}),
            ("setup",compact,{reset();model.page = .setup}),
            ("setup-ready",compact,{reset();model.page = .setup;model.environmentReport=readyReport;model.phones=[readyPhone];model.selectedID=readyPhone.id}),
            ("logs",compact,{reset();model.page = .logs;model.logs=["测试日志：读取设备状态。",String(repeating:"导入路线 · GPX 01 ",count:15)]}),
            ("help",compact,{reset();model.page = .help}),
            ("route-error",compact,{reset();model.error=String(repeating:"无法读取设备。请检查数据线，解锁 iPhone 后刷新。",count:8)}),
            ("route-long-name",compact,{reset();model.route=try! Route(name:"湖畔 Morning 02 · 中英混排路线名称测试：城市公园沿河返回出发点",points:originalRoute.points)}),
            ("route-dateline",compact,{reset();model.route=try! Route(name:"跨日期变更线测试",points:[Point(latitude:30,longitude:179.9),Point(latitude:30.1,longitude:-179.9),Point(latitude:30.2,longitude:179.95)])})
        ]
        var index=0
        var window:NSWindow?
        var renderNext:(()->Void)!
        renderNext={
            guard index < scenes.count else {
                print("PASS: \(scenes.count) app-owned UI captures; isolated library: \(root.path)")
                captureRoutePlaybackMotion(model:model,session:session,output:output.appendingPathComponent("inline-motion"),reset:reset)
                return
            }
            let (name,size,setup)=scenes[index];setup()
            let view=NSHostingView(rootView:ConsoleView(managesDeviceLifecycle:false).environmentObject(model))
            view.frame=CGRect(origin:.zero,size:size)
            let scene=NSWindow(contentRect:view.frame,styleMask:[.borderless],backing:.buffered,defer:false)
            scene.contentView=view;scene.appearance=NSAppearance(named:.darkAqua);scene.setContentSize(size);window=scene
            DispatchQueue.main.asyncAfter(deadline:.now()+0.7) {
                view.layoutSubtreeIfNeeded();view.displayIfNeeded()
                let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
                view.cacheDisplay(in:view.bounds,to:bitmap)
                try! bitmap.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent(name+".png"))
                print("rendered: \(name) \(bitmap.pixelsWide)x\(bitmap.pixelsHigh)")
                window?.contentView=nil;window=nil;index+=1;renderNext()
            }
        }
        DispatchQueue.main.async {
            checkPlaybackControlUpdates(model:model,session:session) {
                checkProgressContinuity(model:model,session:session,output:output.appendingPathComponent("progress-continuity")) {renderNext()}
            }
        };app.run()
    }
}
