import SwiftUI

// A fixed action slot keeps the environment link and neighbouring content still.
struct PlaybackSplitButtons:View {
    @EnvironmentObject private var model:AppModel
    @MotionPreference private var reduced
    @State private var split:CGFloat=0
    private var active:Bool {model.simulation?.kind == "route"}
    var body:some View {
        Color.clear
            .modifier(PlaybackSplitFrame(progress:split,model:model))
            .frame(width:244,height:44)
            .onAppear {split=active ? 1:0}
            .onChange(of:active) {_,value in
                if reduced {split=value ? 1:0}
                else {withAnimation(.timingCurve(0.16,1,0.3,1,duration:0.44)) {split=value ? 1:0}}
            }
    }
}

private struct PlaybackSplitFrame:AnimatableModifier {
    var progress:CGFloat
    // Geometry can remain unchanged when a command finishes. Observe the model
    // here as well so SwiftUI invalidates the modifier's control state.
    @ObservedObject var model:AppModel
    var animatableData:CGFloat {get {progress} set {progress=newValue}}
    func body(content:Content)->some View {
        let p=min(1,max(0,progress))
        let opening=min(1,max(0,(p-0.28)/0.72))
        let reveal=min(1,max(0,(p-0.25)/0.65))
        let width=140+104*p
        let leftWidth=max(1,width-140-8*opening)
        let pauseReveal=min(1,max(0,(p-0.65)/0.35))
        let active=model.simulation?.kind == "route"
        let session=model.simulation
        let paused=model.isChangingRoutePlayback ? model.isResumingRoute:(session?.isPaused ?? false)
        let canPause=active && !model.busy && !model.uncertain && (session?.elapsed() ?? 0)<(session?.duration ?? 0)
        let enabled=active ? !model.busy:(model.canStartRoute && model.route != nil && model.duration != nil)
        ZStack(alignment:.trailing) {
            SplitButtonShape(progress:p).fill(gold)
            SplitButtonShape(progress:p,leftOnly:true).fill(graphite.opacity(0.92)).opacity(opening)
            SplitButtonShape(progress:p,leftOnly:true).stroke(paper.opacity(0.24*opening),lineWidth:1)
            Button {Task {await model.toggleRoutePause()}} label:{
                HStack(spacing:6) {
                    if model.isChangingRoutePlayback {ProgressView().controlSize(.small).scaleEffect(0.7).frame(width:17,height:17)}
                    else {ConsoleIcon(glyph:paused ? .play:.pause,size:17)}
                    TypeText(paused ? "继续":"暂停",size:ConsoleType.item)
                }.fixedSize().frame(width:leftWidth,height:44).contentShape(Rectangle())
                    .playbackEnablementProbe(paused ? "继续":"暂停")
            }.buttonStyle(.plain).foregroundStyle(paper).disabled(!canPause)
                .opacity(pauseReveal*(canPause ? 1:0.4)).offset(x:-(140+8*opening))
                .allowsHitTesting(active).accessibilityHidden(!active)
                .help(paused ? "从暂停处继续路线回放":"暂停回放并保持计划当前位置")
            Button {Task {_=await model.clear()}} label:{
                HStack(spacing:6) {ConsoleIcon(glyph:.stop,size:17);TypeText("停止并清除",size:ConsoleType.item)}
                    .frame(width:140,height:44).contentShape(Rectangle())
                    .playbackEnablementProbe("停止并清除")
            }.buttonStyle(.plain).foregroundStyle(.black).disabled(!enabled)
                .opacity(reveal).allowsHitTesting(active).accessibilityHidden(!active)
                .help("停止回放并清除所选设备模拟定位")
            Button {Task {await model.startRoute()}} label:{
                HStack(spacing:6) {ConsoleIcon(glyph:.play,size:17);TypeText("开始回放",size:ConsoleType.item)}
                    .frame(width:140,height:44).contentShape(Rectangle())
                    .playbackEnablementProbe("开始回放")
            }.buttonStyle(.plain).foregroundStyle(.black).disabled(!enabled || active)
                .opacity(max(0,1-p/0.3)).allowsHitTesting(!active).accessibilityHidden(active)
                .help("将路线发送到所选 iPhone")
        }.frame(width:width,height:44)
            .mask(SplitButtonShape(progress:p))
            .opacity(enabled ? 1:0.45)
            .frame(width:244,height:44,alignment:.trailing)
    }
}

private extension View {
    @ViewBuilder func playbackEnablementProbe(_ name:String)->some View {
        #if UI_INTEGRATION_TESTING
        background(PlaybackEnablementProbe(name:name))
        #else
        self
        #endif
    }
}

#if UI_INTEGRATION_TESTING
// Headless SwiftUI windows do not export AX nodes. Read the real inherited
// enabled environment from the mounted button label instead of recomputing it.
struct PlaybackEnablementProbe:View {
    @Environment(\.isEnabled) private var enabled
    let name:String
    static var values:[String:Bool]=[:]
    var body:some View {
        Color.clear.onAppear {Self.values[name]=enabled}
            .onChange(of:enabled) {_,value in Self.values[name]=value}
            .onChange(of:name) {_,value in Self.values[value]=enabled}
    }
}
#endif

private struct SplitButtonShape:Shape {
    var progress:CGFloat
    var leftOnly=false
    func path(in rect:CGRect)->Path {
        let opening=min(1,max(0,(progress-0.28)/0.72))
        let gap=8*opening
        let leftWidth=max(0,rect.width-140-gap)
        var path=Path()
        func tile(_ r:CGRect,_ left:CGFloat,_ right:CGFloat) {
            guard r.width>0 else {return}
            let l=min(left,r.width/2), q=min(right,r.width/2)
            path.move(to:CGPoint(x:r.minX+l,y:r.minY))
            path.addLine(to:CGPoint(x:r.maxX-q,y:r.minY))
            path.addQuadCurve(to:CGPoint(x:r.maxX,y:r.minY+q),control:CGPoint(x:r.maxX,y:r.minY))
            path.addLine(to:CGPoint(x:r.maxX,y:r.maxY-q))
            path.addQuadCurve(to:CGPoint(x:r.maxX-q,y:r.maxY),control:CGPoint(x:r.maxX,y:r.maxY))
            path.addLine(to:CGPoint(x:r.minX+l,y:r.maxY))
            path.addQuadCurve(to:CGPoint(x:r.minX,y:r.maxY-l),control:CGPoint(x:r.minX,y:r.maxY))
            path.addLine(to:CGPoint(x:r.minX,y:r.minY+l))
            path.addQuadCurve(to:CGPoint(x:r.minX+l,y:r.minY),control:CGPoint(x:r.minX,y:r.minY))
            path.closeSubpath()
        }
        tile(CGRect(x:rect.minX,y:rect.minY,width:leftWidth,height:rect.height),12,12*opening)
        if !leftOnly {tile(CGRect(x:rect.maxX-140,y:rect.minY,width:140,height:rect.height),leftWidth>0 ? 12*opening:12,12)}
        // The disappearing left tile becomes too narrow to carry the outer
        // radius. Clip the union so that contour stays rounded all the way to 0.
        return path.intersection(RoundedRectangle(cornerRadius:12).path(in:rect))
    }
}
