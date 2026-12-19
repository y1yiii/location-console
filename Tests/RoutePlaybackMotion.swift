import SwiftUI
import AppKit

// App-owned view export with isolated model state. No desktop capture or device commands.
@MainActor func captureRoutePlaybackMotion(model:AppModel,session:Simulation,output:URL,reset:@escaping ()->Void) {
    var scene=0
    var window:NSWindow?
    var report:[[String:Any]]=[]
    var next:(()->Void)!
    next={
        guard scene < 4 else {
            try! JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]).write(to:output.appendingPathComponent("report.json"))
            print("PASS: normal/reduced inline progress entrance and exit exports; no device command sent.")
            fflush(stdout);exit(0)
        }
        let reduced=scene >= 2,entering=scene%2 == 0
        let directory=output.appendingPathComponent(reduced ? "reduced":"normal").appendingPathComponent(entering ? "enter":"exit")
        try! FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        reset()
        if !entering {model.simulation=session}
        let view=NSHostingView(rootView:ConsoleView(managesDeviceLifecycle:false).environmentObject(model).environment(\.motionReductionOverride,reduced))
        view.frame=NSRect(x:0,y:0,width:1120,height:700)
        let sceneWindow=NSWindow(contentRect:view.frame,styleMask:[.borderless],backing:.buffered,defer:false)
        sceneWindow.contentView=view;sceneWindow.appearance=NSAppearance(named:.darkAqua);window=sceneWindow
        DispatchQueue.main.asyncAfter(deadline:.now()+0.4) {
            var frames:[NSImage]=[],timings:[Double]=[]
            var started=Date()
            func capture(_ index:Int) {
                view.layoutSubtreeIfNeeded();view.displayIfNeeded()
                let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
                view.cacheDisplay(in:view.bounds,to:bitmap)
                let full=NSImage(data:bitmap.representation(using:.png,properties:[:])!)!
                full.size=view.bounds.size
                let crop=NSImage(size:NSSize(width:1055,height:160))
                crop.lockFocus()
                full.draw(in:NSRect(x:0,y:0,width:1055,height:160),from:NSRect(x:65,y:0,width:1055,height:160),operation:.copy,fraction:1)
                crop.unlockFocus()
                try! NSBitmapImageRep(data:crop.tiffRepresentation!)!.representation(using:.png,properties:[:])!.write(to:directory.appendingPathComponent(String(format:"%02d.png",index)))
                frames.append(crop);timings.append(Date().timeIntervalSince(started)*1000)
            }
            capture(0);started=Date()
            if entering {
                model.busy=true;model.isStartingSimulation=true;model.uncertain=true;model.simulation=session
            } else {
                model.simulation=nil
            }
            let delays:[Double]=[0.02,0.06,0.12,0.24,0.36]
            for (i,delay) in delays.enumerated() {
                DispatchQueue.main.asyncAfter(deadline:.now()+delay) {
                    capture(i+1)
                    if i == delays.count-1 {
                        let strip=NSImage(size:NSSize(width:1055,height:1092))
                        strip.lockFocus();NSColor(calibratedWhite:0.065,alpha:1).setFill();NSRect(x:0,y:0,width:1055,height:1092).fill()
                        for (n,frame) in frames.enumerated() {
                            let y=(5-n)*182
                            frame.draw(in:NSRect(x:0,y:y+22,width:1055,height:160))
                            let label=n == 0 ? "before":String(format:"%.0f ms",timings[n])
                            (label as NSString).draw(at:NSPoint(x:8,y:y+3),withAttributes:[.font:NSFont.systemFont(ofSize:11),.foregroundColor:NSColor.white])
                        }
                        strip.unlockFocus()
                        try! NSBitmapImageRep(data:strip.tiffRepresentation!)!.representation(using:.png,properties:[:])!.write(to:directory.appendingPathComponent("filmstrip.png"))
                        report.append(["reduced":reduced,"entering":entering,"capture_ms":timings,"directory":directory.path,"scope":"Current ConsoleView in isolated model, cropped to entire bottom deck; entry simulates dispatch, exit simulates successful clear. Inactive native control colors and screen presentation/FPS are not certified by cacheDisplay exports."])
                        window?.contentView=nil;window=nil;scene+=1;next()
                    }
                }
            }
        }
    }
    DispatchQueue.main.async {next()}
}
