import SwiftUI
import AppKit

// Capture both states in one mounted view, including the native bar's pixels.
// Matching wrapper frames alone misses the native determinate/indeterminate swap.
@MainActor func checkProgressContinuity(model:AppModel,session:Simulation,output:URL,done:@escaping ()->Void) {
    try! FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
    var held=session;held.pausedAt=Date();held.elapsedBeforePause=150
    model.simulation=held;model.busy=false;model.uncertain=false;model.isClearingSimulation=false
    let view=NSHostingView(rootView:RoutePlaybackProgress(session:held).environmentObject(model)
        .frame(width:320).frame(width:360,height:140).background(graphite).foregroundStyle(paper))
    view.frame=NSRect(x:0,y:0,width:360,height:140)
    let window=NSWindow(contentRect:view.frame,styleMask:[.borderless],backing:.buffered,defer:false)
    window.contentView=view;window.appearance=NSAppearance(named:.darkAqua)
    func capture(_ name:String)->Data {
        view.layoutSubtreeIfNeeded();view.displayIfNeeded()
        let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
        view.cacheDisplay(in:view.bounds,to:bitmap)
        try! bitmap.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent(name+".png"))
        let image=bitmap.cgImage!,scale=CGFloat(image.height)/140
        let strip=image.cropping(to:CGRect(x:20*scale,y:66*scale,width:320*scale,height:8*scale))!
        return NSBitmapImageRep(cgImage:strip).representation(using:.png,properties:[:])!
    }
    DispatchQueue.main.asyncAfter(deadline:.now()+0.4) {
        let before=capture("before")
        model.busy=true;model.isClearingSimulation=true
        DispatchQueue.main.asyncAfter(deadline:.now()+0.3) {
            let after=capture("clearing")
            guard before == after else {
                print("FAIL: playback/clearing bar pixels differ in the same mounted view.");fflush(stdout);exit(1)
            }
            DispatchQueue.main.asyncAfter(deadline:.now()+1.2) {
                guard before == capture("clearing-wait") else {
                    print("FAIL: clearing bar changed while waiting.");fflush(stdout);exit(1)
                }
                window.contentView=nil
                print("PASS: mounted playback/clearing progress strip is pixel-identical immediately and after waiting. No device command sent.")
                done()
            }
        }
    }
}
