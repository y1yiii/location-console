import SwiftUI
import AppKit
import CoreText

// Every rendered string uses explicit Latin and Chinese runs, including mixed units.
enum ConsoleFonts {
    static var latinName = "JosefinSansRoman-Thin"
    static func register() {
        for name in ["LXGWWenKaiLite-Light.ttf", "JosefinSans.ttf"] {
            let url = Bundle.main.resourceURL!.appendingPathComponent("Fonts").appendingPathComponent(name)
            var error: Unmanaged<CFError>?
            precondition(CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error), "Cannot load bundled font")
            if name == "JosefinSans.ttf" {
                let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as! [CTFontDescriptor]
                latinName = CTFontDescriptorCopyAttribute(descriptors[0], kCTFontNameAttribute) as! String
            }
        }
        let font = latinNS(24)
        precondition((CTFontCopyVariation(font as CTFont) as? [NSNumber:NSNumber])?[NSNumber(value:0x77676874)]?.intValue == 300)
        let text = "定位控制湖畔晨跑路线回放固定环境检查开始时长配速速度"
        var glyphs = [CGGlyph](repeating:0,count:text.utf16.count)
        precondition(CTFontGetGlyphsForCharacters(NSFont(name:"LXGWWenKaiLite-Light",size:24)! as CTFont,Array(text.utf16),&glyphs,glyphs.count))
    }
    static func latinNS(_ size: CGFloat) -> NSFont {
        let descriptor = NSFontDescriptor(name:latinName,size:size).addingAttributes([
            .variation: [NSNumber(value:0x77676874):NSNumber(value:300)],
            .cascadeList: [NSFontDescriptor(name:"LXGWWenKaiLite-Light",size:size)]
        ])
        return NSFont(descriptor:descriptor,size:size)!
    }
    static func latin(_ size:CGFloat) -> Font { Font(latinNS(size)) }
    static func chinese(_ size:CGFloat) -> Font { .custom("LXGWWenKaiLite-Light",size:size) }
    static func isLatin(_ c:Character) -> Bool {
        c.unicodeScalars.allSatisfy { $0.value < 128 || [0x2032,0x2033,0x00B0,0x2212].contains($0.value) }
    }
    static func text(_ string:String,size:CGFloat) -> Text {
        var result = Text("")
        var run = ""
        var latin:Bool? = nil
        for c in string {
            let next = isLatin(c)
            if let previous=latin, next != previous {
                result = result + Text(run).font(previous ? self.latin(size) : chinese(size))
                run = ""
            }
            latin = next; run.append(c)
        }
        if let latin { result = result + Text(run).font(latin ? self.latin(size) : chinese(size)) }
        return result
    }
}
// Compact native type scale. Families and Light weights remain the approved pair.
enum ConsoleType {
    static let caption:CGFloat = 11
    static let label:CGFloat = 12
    static let small:CGFloat = 13
    static let body:CGFloat = 14
    static let item:CGFloat = 15
    static let bodyHeading:CGFloat = 16
    static let section:CGFloat = 17
    static let brand:CGFloat = 15
    static let brandTracking:CGFloat = 0.8
    static let heading:CGFloat = 20
    static let page:CGFloat = 22
    static let value:CGFloat = 24
    static let timer:CGFloat = 28
}

struct TypeText: View {
    let value:String
    var size:CGFloat = ConsoleType.body
    init(_ value:String,size:CGFloat=ConsoleType.body) { self.value=value;self.size=size }
    var body:some View { ConsoleFonts.text(value,size:size) }
}
let gold=Color(red:0.94,green:0.82,blue:0.20)
let paleGold=Color(red:0.96,green:0.91,blue:0.64)
let paper=Color(red:0.94,green:0.94,blue:0.90)
let dim=Color(red:0.65,green:0.69,blue:0.67)
let graphite=Color(red:0.065,green:0.075,blue:0.078)
let separator=Color.white.opacity(0.12)

enum ConsoleArtwork {
    // Read this bundle's artwork directly instead of a cached LaunchServices icon.
    static let applicationIcon:NSImage = {
        let name=Bundle.main.object(forInfoDictionaryKey:"CFBundleIconFile") as? String ?? "AppIcon"
        if let url=Bundle.main.url(forResource:name,withExtension:"icns"),let image=NSImage(contentsOf:url) {return image}
        return NSApp.applicationIconImage
    }()
}

struct ConsoleView: View {
    @EnvironmentObject var model:AppModel
    @MotionPreference private var reduced
    @Namespace private var railMotion
    @Namespace private var routeMotion
    var managesDeviceLifecycle = true
    @State private var focusedInput:InputFocus?
    @State private var routeToRename:SavedRoute?
    @State private var pendingDeletion:SavedRoute?
    @State private var showDeletion=false
    private enum InputFocus {case duration,pace,latitude,longitude}
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                Image(nsImage:ConsoleArtwork.applicationIcon).resizable().scaledToFit().frame(width:22,height:22)
                Text(AppIdentity.name).font(ConsoleFonts.latin(ConsoleType.brand))
                    .tracking(ConsoleType.brandTracking)
                    .alignmentGuide(VerticalAlignment.center) {dimensions in
                        // Align the visible wordmark, rather than the font's line box.
                        let title=NSAttributedString(string:AppIdentity.name,attributes:[.font:ConsoleFonts.latinNS(ConsoleType.brand)])
                        let ink=CTLineGetBoundsWithOptions(CTLineCreateWithAttributedString(title),.useGlyphPathBounds)
                        return dimensions[.firstTextBaseline]-ink.midY
                    }
                Spacer()
                Circle().fill(model.deviceConnectionConfirmed ? gold:dim).frame(width:6,height:6)
                Menu {
                    ForEach(model.phones) {phone in
                        Button {model.selectedID=phone.id} label:{TypeText("\(phone.name) · \(phone.stateLabel)")}
                    }
                } label:{
                    HStack(spacing:8) {
                        Image(nsImage:ConsoleGlyph.device.menuImage).resizable().frame(width:18,height:18)
                        TypeText(model.selectedPhone?.name ?? "选择 iPhone",size:ConsoleType.body).lineLimit(1)
                    }
                }.menuStyle(.borderlessButton).fixedSize().disabled(model.phones.isEmpty || model.busy || model.simulation != nil)
                TypeText(model.deviceConnectionLabel,size:ConsoleType.small).foregroundStyle(dim)
                Button {Task {await model.refresh()}} label:{ConsoleIcon(glyph:.refresh,size:18).frame(width:28,height:28)}
                    .buttonStyle(QuietPressStyle()).disabled(!model.canRefresh).help("刷新设备").accessibilityLabel("刷新设备")
            }.padding(.leading,92).padding(.trailing,24).frame(height:56)
                .background(Color.white.opacity(0.025))
            Rectangle().fill(separator).frame(height:1)
            HStack(spacing:0) {
                navigationRail
                Rectangle().fill(separator).frame(width:1)
                VStack(spacing:0) {
                    AppErrorBanner()
                    ZStack(alignment:.topLeading) {
                      if model.page == .route {
                       VStack(spacing:0) {
                        HStack(spacing:0) {
                            routeLibrary.frame(width:220)
                            Rectangle().fill(separator).frame(width:1)
                            routeWorkspace
                        }
                        Rectangle().fill(separator).frame(height:1).padding(.horizontal,22)
                        playbackDeck
                       }.transition(ConsoleMotion.page(reduced))
                      } else {
                        auxiliaryPage(model.page ?? .route).id(model.page).transition(ConsoleMotion.page(reduced))
                      }
                    }
                    if model.page != .route || routeSession == nil {SessionStrip()}
                    if model.busy && !model.isChangingRoutePlayback && !model.isPreparingRoute && !(model.page == .route && routeSession != nil && model.isClearingSimulation) {
                        HStack(spacing:10) {
                            ProgressView().controlSize(.small).scaleEffect(0.7).frame(width:16)
                            TypeText(model.operation,size:ConsoleType.small).lineLimit(2)
                            if model.isRefreshing || model.isCheckingEnvironment {
                                Button {model.cancelRead()} label:{TypeText("取消",size:ConsoleType.small)}.buttonStyle(QuietPressStyle())
                            }
                            Spacer(minLength:4)
                        }.foregroundStyle(dim).padding(.horizontal,24).padding(.vertical,8).frame(minHeight:35)
                    }

                }
            }
        }.background(graphite).foregroundStyle(paper).tint(gold)
            .font(ConsoleFonts.chinese(ConsoleType.body)).preferredColorScheme(.dark)
            .ignoresSafeArea(.container,edges:.top)
            .sheet(item:$routeToRename) {entry in
                RouteRenameSheet(entry:entry).environmentObject(model)
            }
            .alert("删除路线？",isPresented:$showDeletion,presenting:pendingDeletion) {entry in
                Button("删除",role:.destructive) {model.deleteRoute(entry.id);pendingDeletion=nil}
                Button("取消",role:.cancel) {pendingDeletion=nil}
            } message:{entry in Text("将“\(entry.name)”从路线库移除，副本移到废纸篓；原始 GPX 文件保留。")}
            .alert("路线已按计划到达终点",isPresented:$model.showRouteCompletion) {
                Button("知道了",role:.cancel) {}
                Button("停止并清除") {Task {await model.clear()}}
            } message:{Text(model.routeCompletionMessage)}
            .task {
                guard managesDeviceLifecycle else {return}
                await model.prepare()
                await model.monitorDeviceStatus()
            }
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) {_ in
                guard managesDeviceLifecycle else {return}
                model.deviceSnapshotFresh=false
                Task {await model.updateDeviceStatus()}
            }
    }
    private var navigationRail:some View {
        VStack(spacing:20) {
            nav(.route,.route,"路线回放")
            nav(.coordinate,.location,"固定定位")
            nav(.setup,.environment,"环境检查")
            nav(.logs,.logs,"运行日志")
            Spacer()
            nav(.home,.home,"控制台")
            nav(.help,.help,"帮助与设置")
        }.padding(.top,24).padding(.bottom,18).frame(width:64)
    }
    private func nav(_ page:Page,_ icon:ConsoleGlyph,_ label:String)->some View {
        Button {navigate(page)} label:{
            ConsoleIcon(glyph:icon,size:22).frame(width:46,height:48)
                .foregroundStyle(model.page==page ? gold:dim)
                .background {
                    if model.page==page {selectionPlate("rail",namespace:railMotion,fill:0.10,border:0)}
                }
        }.buttonStyle(QuietPressStyle()).help(label).accessibilityLabel(label)
            .accessibilityAddTraits(model.page == page ? .isSelected:[])
    }
    private func navigate(_ page:Page) {
        focusedInput=nil
        ConsoleMotion.perform(reduced) {model.page=page}
    }
    @ViewBuilder private func selectionPlate(_ id:String,namespace:Namespace.ID,fill:Double,border:Double)->some View {
        let plate=RoundedRectangle(cornerRadius:7).fill(gold.opacity(fill))
            .overlay(RoundedRectangle(cornerRadius:7).stroke(gold.opacity(border)))
        if reduced {plate} else {plate.matchedGeometryEffect(id:id,in:namespace)}
    }
    private func focus(_ input:InputFocus,_ focused:Bool) {
        if focused {focusedInput=input} else if focusedInput==input {focusedInput=nil}
    }
    private var routeLibrary:some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                TypeText("路线",size:ConsoleType.section)
                Spacer()
                Button {model.importGPX()} label:{ConsoleIcon(glyph:.add,size:20).frame(width:28,height:24)}
                    .buttonStyle(.bordered).modifier(QuietHover()).disabled(model.busy || model.simulation != nil).help("导入 GPX").accessibilityLabel("导入 GPX")
            }.padding(.bottom,5)
            ScrollView {
                VStack(spacing:6) {
                    ForEach(model.savedRoutes) {entry in
                        HStack(spacing:8) {
                            Button {ConsoleMotion.perform(reduced) {model.selectRoute(entry.id)}} label:{
                                HStack(spacing:12) {
                                    ConsoleIcon(glyph:.route,size:19).foregroundStyle(model.selectedRouteID==entry.id ? gold:dim)
                                    VStack(alignment:.leading,spacing:5) {
                                        TypeText(entry.name,size:ConsoleType.item).lineLimit(2)
                                        TypeText(String(format:"%.2f km",entry.distance/1000),size:ConsoleType.small).foregroundStyle(dim)
                                    }
                                    Spacer(minLength:0)
                                }.padding(.vertical,12).padding(.leading,10).contentShape(Rectangle())
                            }.buttonStyle(QuietPressStyle(hoverFeedback:false))
                                .accessibilityAddTraits(model.selectedRouteID == entry.id ? .isSelected:[])
                            Menu {
                                Button {ConsoleMotion.perform(reduced) {model.selectRoute(entry.id)}} label:{TypeText("选用路线")}
                                Button {routeToRename=entry} label:{TypeText("重命名…")}
                                Divider()
                                Button(role:.destructive) {pendingDeletion=entry;showDeletion=true} label:{TypeText("删除路线")}
                            } label:{Image(nsImage:ConsoleGlyph.more.menuImage).resizable().frame(width:18,height:18).frame(width:20,height:32)}
                                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(.trailing,8)
                                .accessibilityLabel("路线操作 \(entry.name)")
                        }.background {
                            if model.selectedRouteID==entry.id {selectionPlate("route",namespace:routeMotion,fill:0.08,border:0.8)}
                        }.modifier(RouteRowHover()).disabled(model.busy || model.simulation != nil)
                    }
                    if model.savedRoutes.isEmpty {TypeText("导入一条 GPX 路线",size:ConsoleType.body).foregroundStyle(dim).padding(.vertical,35)}
                }.padding(1)
            }
        }.padding(18)
    }
    private var routeWorkspace:some View {
        VStack(spacing:0) {
            HStack(alignment:.firstTextBaseline) {
                TypeText(model.route?.name ?? "路线预览",size:ConsoleType.heading).lineLimit(1).truncationMode(.middle)
                    .help(model.route?.name ?? "路线预览")
                Spacer(minLength:20)
                TypeText(model.route.map{String(format:"%.2f km",$0.distance/1000)} ?? "— km",size:ConsoleType.value)
            }.padding(.horizontal,25).frame(height:58)
            Rectangle().fill(separator).frame(height:1).padding(.horizontal,22)
            ZStack {
                if let session=model.simulation,session.kind == "route",(!model.uncertain || model.isChangingRoutePlayback),let duration=session.duration,duration > 0 {
                    TimelineView(.periodic(from:.now,by:1)) {context in
                        InstrumentTrace(route:model.route,progress:min(1,max(0,session.elapsed(at:context.date)/duration)))
                    }
                } else {InstrumentTrace(route:model.route).id(model.selectedRouteID).transition(.opacity)}
            }
                .padding(.horizontal,22).padding(.top,16).padding(.bottom,6)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    private var playbackDeck:some View {
        HStack(alignment:.center,spacing:0) {
            VStack(alignment:.leading,spacing:10) {
                HStack(alignment:.center,spacing:24) {
                    VStack(alignment:.leading,spacing:8) {
                        TypeText("时长",size:ConsoleType.body).foregroundStyle(dim)
                        LatinInput(text:$model.durationText,size:ConsoleType.timer,placeholder:"00:00",label:"回放时长，分和秒或总秒数",onFocusChange:{focus(.duration,$0)})
                            .frame(height:35)
                            .transaction {$0.animation=nil}
                            .padding(.horizontal,14).padding(.vertical,7).frame(width:156)
                            .modifier(InputFeedback(focused:focusedInput == .duration,invalid:model.duration == nil && model.route != nil && model.paceDraft == nil))
                            .disabled(model.route==nil || model.busy || model.simulation != nil).accessibilityLabel("回放时长，分和秒或总秒数")
                    }
                    Rectangle().fill(separator).frame(width:1,height:54)
                    paceEditor
                    Rectangle().fill(separator).frame(width:1,height:54)
                    metric("速度",model.speed.map{String(format:"%.1f km/h",$0)} ?? "—")
                }
                HStack {
                    Button {model.resetDuration()} label:{HStack(spacing:5){ConsoleIcon(glyph:.reset,size:14);TypeText("重置配速",size:ConsoleType.label)}}.buttonStyle(QuietPressStyle()).foregroundStyle(dim).disabled(model.route == nil || model.busy || model.simulation != nil)
                    Spacer()
                    if let message=model.timingInputError {TypeText(message,size:ConsoleType.label).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)}
                }
            }.frame(width:538,alignment:.leading)
            ZStack {
                if let session=routeSession {
                    RoutePlaybackProgress(session:session).transition(.opacity)
                }
            }.frame(maxWidth:.infinity).padding(.horizontal,24)
                .animation(ConsoleMotion.change(reduced),value:routeSession != nil)
            VStack(spacing:4) {
                HStack(spacing:8) {
                    if let session=routeSession, !model.uncertain || model.isChangingRoutePlayback {
                        let paused=model.isChangingRoutePlayback ? model.isResumingRoute:session.isPaused
                        Button {Task {await model.toggleRoutePause()}} label:{
                            HStack(spacing:6) {
                                if model.isChangingRoutePlayback {
                                    ProgressView().controlSize(.small).scaleEffect(0.7).frame(width:17,height:17)
                                } else {ConsoleIcon(glyph:paused ? .play:.pause,size:17)}
                                TypeText(paused ? "继续":"暂停",size:ConsoleType.item)
                            }.frame(width:72,height:36)
                        }.buttonStyle(.bordered)
                            .disabled(model.busy || session.elapsed() >= (session.duration ?? 0))
                            .help(paused ? "从暂停处继续路线回放":"暂停回放并保持计划当前位置")
                            .transition(.opacity)
                    }
                    Button {
                        Task {if routeSession != nil {_=await model.clear()} else {await model.startRoute()}}
                    } label:{
                        HStack(spacing:6) {
                            ConsoleIcon(glyph:routeSession == nil ? .play:.stop,size:17)
                            TypeText(routeSession == nil ? "开始回放":"停止并清除",size:ConsoleType.item)
                        }.foregroundStyle(.black).id(routeSession != nil).transition(.opacity)
                            .frame(width:112,height:36)
                    }
                        .buttonStyle(.borderedProminent)
                        .disabled(routeSession != nil ? model.busy:(!model.canStartRoute || model.route == nil || model.duration == nil))
                        .help(routeSession == nil ? "将路线发送到所选 iPhone":"停止回放并清除所选设备模拟定位")
                }.animation(ConsoleMotion.change(reduced),value:routeSession != nil)
                Button {navigate(.setup)} label:{TypeText("检查环境",size:ConsoleType.label).frame(width:136,height:28)}
                    .buttonStyle(QuietTextStyle()).help("查看环境与设备准备")
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,26).padding(.vertical,20)
    }
    private var routeSession:Simulation? {
        guard let session=model.simulation,session.kind == "route" else {return nil}
        return session
    }
    private var paceEditor:some View {
        VStack(alignment:.leading,spacing:8) {
            TypeText("配速",size:ConsoleType.body).foregroundStyle(dim)
            HStack(spacing:6) {
                LatinInput(text:Binding(get:{model.paceInputText},set:{model.setPaceInput($0)}),
                           size:ConsoleType.value,placeholder:"5:00",label:"每公里配速，分和秒",onFocusChange:{focus(.pace,$0)})
                    .frame(height:35)
                    .transaction {$0.animation=nil}
                TypeText("/km",size:ConsoleType.small).foregroundStyle(dim)
                    .fixedSize()
            }.padding(.horizontal,14).padding(.vertical,7).frame(width:156)
                .modifier(InputFeedback(focused:focusedInput == .pace,invalid:model.paceInputInvalid))
                .disabled(model.route==nil || model.busy || model.simulation != nil).help("每公里分:秒，例如 5:30；修改后自动计算时长")
        }
    }
    private func metric(_ title:String,_ value:String)->some View {
        VStack(alignment:.leading,spacing:8) {
            TypeText(title,size:ConsoleType.body).foregroundStyle(dim)
            TypeText(value,size:ConsoleType.value).lineLimit(1).minimumScaleFactor(0.8)
                .frame(height:49,alignment:.leading)
        }.frame(minWidth:128,alignment:.leading)
    }
    private func auxiliaryPage(_ page:Page)->some View {
        ScrollView {
            VStack(alignment:.leading,spacing:22) {
                switch page {
                case .home: HomePanel()
                case .setup: EnvironmentPanel()
                case .logs: LogsPanel()
                case .help: HelpPanel()
                case .coordinate:
                    TypeText("固定定位",size:ConsoleType.page)
                    CoordinateMap(selectedPoint:coordinatePoint,seed:model.route?.points.first,isEnabled:!model.busy && model.simulation == nil) {point in
                        model.latitude=String(format:"%.6f",point.latitude)
                        model.longitude=String(format:"%.6f",point.longitude)
                    }.frame(height:350).clipShape(RoundedRectangle(cornerRadius:8))
                    HStack(spacing:30) {
                        field("纬度",input:.latitude,value:$model.latitude,prompt:"30.000000")
                        field("经度",input:.longitude,value:$model.longitude,prompt:"120.000000")
                    }.disabled(model.busy || model.simulation != nil)
                    Button {Task {await model.startCoordinate()}} label:{TypeText("应用固定坐标",size:ConsoleType.item).foregroundStyle(.black)}
                        .buttonStyle(.borderedProminent).disabled(!model.canStart)
                    TypeText("点击地图选点，或输入经纬度；确认后再应用。结束时请停止并清除。",size:ConsoleType.body).foregroundStyle(dim)
                    if !model.canStart && model.simulation == nil {
                        Button {navigate(.setup)} label:{TypeText("检查环境与设备准备",size:ConsoleType.body).foregroundStyle(paleGold)}.buttonStyle(.bordered)
                    }
                case .route: EmptyView()
                }
            }.padding(38).frame(maxWidth:.infinity,alignment:.topLeading)
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
    }
    private var coordinatePoint:Point? {
        guard let lat=Double(model.latitude),let lon=Double(model.longitude) else {return nil}
        let point=Point(latitude:lat,longitude:lon)
        return point.valid ? point:nil
    }
    private func field(_ title:String,input:InputFocus,value:Binding<String>,prompt:String)->some View {
        VStack(alignment:.leading,spacing:12) {
            TypeText(title,size:ConsoleType.item).foregroundStyle(dim)
            LatinInput(text:value,size:ConsoleType.page,placeholder:prompt,label:title,onFocusChange:{focus(input,$0)})
                .frame(height:30).transaction {$0.animation=nil}.padding(8)
                .background(Color.white.opacity(0.04),in:RoundedRectangle(cornerRadius:5))
                .modifier(InputFeedback(focused:focusedInput == input,idle:separator))
        }
    }
}

struct InstrumentTrace:View {
    let route:Route?
    var progress:Double? = nil
    var body:some View {
        GeometryReader {g in
            Canvas {context,size in
                let frame=CGRect(x:65,y:18,width:max(1,size.width-84),height:max(1,size.height-61))
                var grid=Path()
                for i in 0...24 {let x=frame.minX+CGFloat(i)/24*frame.width;grid.move(to:CGPoint(x:x,y:frame.minY));grid.addLine(to:CGPoint(x:x,y:frame.maxY))}
                for i in 0...16 {let y=frame.minY+CGFloat(i)/16*frame.height;grid.move(to:CGPoint(x:frame.minX,y:y));grid.addLine(to:CGPoint(x:frame.maxX,y:y))}
                context.stroke(grid,with:.color(.white.opacity(0.045)),lineWidth:0.6)
                var axes=Path();axes.move(to:CGPoint(x:frame.minX,y:frame.minY));axes.addLine(to:CGPoint(x:frame.minX,y:frame.maxY));axes.addLine(to:CGPoint(x:frame.maxX,y:frame.maxY))
                context.stroke(axes,with:.color(paper.opacity(0.65)),lineWidth:0.7)
                guard let route else {return}
                let samples=route.points.count <= 1000 ? route.points:(0..<1000).map {route.point(at:Double($0)/999)}
                let origin=samples[0].longitude
                func longitude(_ point:Point)->Double {
                    var delta=point.longitude-origin
                    if delta > 180 {delta -= 360};if delta < -180 {delta += 360}
                    return origin+delta
                }
                let minLon=samples.map(longitude).min()!,maxLon=samples.map(longitude).max()!
                let minLat=samples.map(\.latitude).min()!,maxLat=samples.map(\.latitude).max()!
                let lonMid=(minLon+maxLon)/2,latMid=(minLat+maxLat)/2,cosLat=max(0.01,cos(latMid * .pi/180))
                let inset=min(35,frame.height*0.10)
                let scale=min((frame.width-inset*2)/max(0.000001,(maxLon-minLon)*cosLat),(frame.height-inset*2)/max(0.000001,maxLat-minLat))
                func project(_ p:Point)->CGPoint {CGPoint(x:frame.midX+(longitude(p)-lonMid)*cosLat*scale,y:frame.midY-(p.latitude-latMid)*scale)}
                let plot=samples.map(project)
                var trace=Path();trace.addLines(plot)
                context.stroke(trace,with:.color(gold),style:StrokeStyle(lineWidth:2.5,lineCap:.round,lineJoin:.round))
                if let progress {
                    let point=project(route.point(at:progress))
                    context.fill(Path(ellipseIn:CGRect(x:point.x-5,y:point.y-5,width:10,height:10)),with:.color(paper))
                    context.draw(ConsoleFonts.text("计划位置",size:ConsoleType.small).foregroundColor(paper),at:CGPoint(x:frame.maxX,y:frame.minY+8),anchor:.trailing)
                }
                for i in 0...2 {
                    let fraction=CGFloat(i)/2,x=frame.minX+fraction*frame.width,y=frame.minY+fraction*frame.height
                    let rawLon=lonMid+Double((x-frame.midX)/scale)/cosLat
                    let lon=(rawLon+540).truncatingRemainder(dividingBy:360)-180
                    let lat=latMid-Double((y-frame.midY)/scale)
                    context.draw(ConsoleFonts.text(String(format:"%.4f°",lon),size:ConsoleType.caption).foregroundColor(dim),at:CGPoint(x:x,y:frame.maxY+20),anchor:i==0 ? .leading:(i==2 ? .trailing:.center))
                    context.draw(ConsoleFonts.text(String(format:"%.4f°",lat),size:ConsoleType.caption).foregroundColor(dim),at:CGPoint(x:frame.minX-8,y:y),anchor:.trailing)
                }
                for i in 0...24 {
                    let x=frame.minX+CGFloat(i)/24*frame.width
                    var tick=Path();tick.move(to:CGPoint(x:x,y:frame.maxY));tick.addLine(to:CGPoint(x:x,y:frame.maxY-(i%4==0 ? 7:3)))
                    context.stroke(tick,with:.color(paper.opacity(0.6)),lineWidth:0.7)
                }
                for (index,p) in [plot.first!,plot.last!].enumerated() {
                    let close=hypot(plot.first!.x-plot.last!.x,plot.first!.y-plot.last!.y)<24
                    let point=CGPoint(x:p.x+(close ? (index==0 ? -11:11):0),y:p.y)
                    let dot=Path(ellipseIn:CGRect(x:point.x-10,y:point.y-10,width:20,height:20))
                    context.fill(dot,with:.color(index==0 ? gold:graphite));context.stroke(dot,with:.color(gold),lineWidth:1)
                    context.draw(ConsoleFonts.text(index==0 ? "起":"终",size:ConsoleType.caption).foregroundColor(index==0 ? graphite:gold),at:point)
                }
            }
            if route == nil {TypeText("导入 GPX 预览轨迹",size:ConsoleType.bodyHeading).foregroundStyle(dim).frame(width:g.size.width,height:g.size.height)}
        }.accessibilityLabel("路线轨迹预览")
    }
}
