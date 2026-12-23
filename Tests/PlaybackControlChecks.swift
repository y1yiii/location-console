import SwiftUI
import AppKit

// Keep the same mounted view while commands finish: static scene exports cannot
// detect an animation modifier retaining the dispatch-time disabled state.
@MainActor func checkPlaybackControlUpdates(model:AppModel,session:Simulation,done:@escaping ()->Void) {
    model.simulation=session;model.busy=true;model.uncertain=true
    let view=NSHostingView(rootView:PlaybackSplitButtons().environmentObject(model))
    view.frame=NSRect(x:0,y:0,width:244,height:44)
    let window=NSWindow(contentRect:view.frame,styleMask:[.borderless],backing:.buffered,defer:false)
    window.contentView=view
    PlaybackEnablementProbe.values=[:]
    func check(_ expected:[String:Bool],_ next:@escaping ()->Void) {
        DispatchQueue.main.asyncAfter(deadline:.now()+0.2) {
            view.layoutSubtreeIfNeeded();view.displayIfNeeded()
            let actual=PlaybackEnablementProbe.values
            for (name,enabled) in expected {
                if actual[name] != enabled {
                    print("FAIL: live control \(name), expected enabled=\(enabled), got \(actual)");fflush(stdout);exit(1)
                }
            }
            next()
        }
    }
    check(["暂停":false,"停止并清除":false]) {
        model.busy=false;model.uncertain=false
        check(["暂停":true,"停止并清除":true]) {
            model.busy=true;model.isChangingRoutePlayback=true
            check(["暂停":false,"停止并清除":false]) {
                var paused=session;paused.pausedAt=Date();paused.elapsedBeforePause=120
                model.simulation=paused;model.isChangingRoutePlayback=false;model.busy=false
                check(["继续":true,"停止并清除":true]) {
                    model.uncertain=true
                    check(["继续":false,"停止并清除":true]) {
                        window.orderOut(nil);window.contentView=nil
                        print("PASS: mounted playback controls recover after dispatch/pause; uncertain state retains clear. No device commands sent.")
                        done()
                    }
                }
            }
        }
    }
}
