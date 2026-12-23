import SwiftUI
import AppKit

/// Authored on a 24-point grid. One optical weight, round caps and open contours.
enum ConsoleGlyph: String, CaseIterable {
    case pause, route, location, environment, logs, add, more, play, device, warning, reset, home, help, refresh, stop, close, export

    // AppKit-backed Menu labels require an Image rather than an arbitrary SwiftUI shape.
    var menuImage: NSImage {
        let image=NSImage(size:CGSize(width:24,height:24),flipped:false) { rect in
            guard let context=NSGraphicsContext.current?.cgContext else {return false}
            context.setStrokeColor(NSColor.white.cgColor)
            context.setFillColor(NSColor.white.cgColor)
            context.setLineWidth(1.3); context.setLineCap(.round); context.setLineJoin(.round)
            context.addPath(ConsoleIconOutline(glyph:self).path(in:rect).cgPath);context.strokePath()
            context.addPath(ConsoleIconDots(glyph:self).path(in:rect).cgPath);context.fillPath()
            return true
        }
        image.isTemplate=true
        return image
    }
}

struct ConsoleIcon: View {
    let glyph: ConsoleGlyph
    var size: CGFloat = 24
    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width, geometry.size.height) / 24
            ZStack {
                ConsoleIconOutline(glyph: glyph)
                    .stroke(style: StrokeStyle(lineWidth: 1.3 * scale, lineCap: .round, lineJoin: .round))
                ConsoleIconDots(glyph: glyph).fill()
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

private struct ConsoleIconOutline: Shape {
    let glyph: ConsoleGlyph
    func path(in rect: CGRect) -> Path {
        var p = Path()
        func move(_ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x:x,y:y)) }
        func line(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: CGPoint(x:x,y:y)) }
        func circle(_ x: CGFloat,_ y: CGFloat,_ r: CGFloat) { p.addEllipse(in:CGRect(x:x-r,y:y-r,width:r*2,height:r*2)) }
        func curve(_ x: CGFloat,_ y: CGFloat,_ a: CGFloat,_ b: CGFloat,_ c: CGFloat,_ d: CGFloat) {
            p.addCurve(to:CGPoint(x:x,y:y),control1:CGPoint(x:a,y:b),control2:CGPoint(x:c,y:d))
        }
        switch glyph {
        case .pause:
            move(8,5);line(8,19);move(16,5);line(16,19)
        case .route:
            circle(5,5,2); circle(19,19,2)
            move(5,7); curve(12,12,5,12,7,12); curve(19,17,17,12,19,12)
        case .location:
            circle(12,12,6.5); circle(12,12,2)
            move(12,2); line(12,5.5); move(18.5,12); line(22,12)
            move(12,18.5); line(12,22); move(2,12); line(5.5,12)
        case .environment:
            move(8,3.5); line(5.5,3.5); curve(3.5,5.5,4.4,3.5,3.5,4.4); line(3.5,8)
            move(16,3.5); line(18.5,3.5); curve(20.5,5.5,19.6,3.5,20.5,4.4); line(20.5,8)
            move(20.5,16); line(20.5,18.5); curve(18.5,20.5,20.5,19.6,19.6,20.5); line(16,20.5)
            move(8,20.5); line(5.5,20.5); curve(3.5,18.5,4.4,20.5,3.5,19.6); line(3.5,16)
            move(7.5,12); line(10.5,15); line(16.5,9)
        case .logs:
            move(5,4); line(5,20)
            move(10,5); line(20,5); move(10,12); line(17,12); move(10,19); line(20,19)
        case .add:
            move(12,4); line(12,20); move(4,12); line(20,12)
        case .home:
            for (x,y) in [(CGFloat(4),CGFloat(4)),(14,4),(4,14),(14,14)] {
                p.addRoundedRect(in:CGRect(x:x,y:y,width:6,height:6),cornerSize:CGSize(width:1.2,height:1.2))
            }
        case .help:
            circle(12,12,9);move(9,8);curve(15,8,9,4,15,4);curve(12,13,15,11,12,10);line(12,14)
        case .refresh:
            move(19,7);curve(4,12,15,0,4,3);curve(18,18,4,20,12,24);move(19,3);line(19,7);line(15,7)
        case .stop:
            p.addRoundedRect(in:CGRect(x:5,y:5,width:14,height:14),cornerSize:CGSize(width:2,height:2))
        case .close:
            move(6,6);line(18,18);move(18,6);line(6,18)
        case .export:
            move(4,15);line(4,19);line(20,19);line(20,15)
            move(12,15);line(12,3);move(7,8);line(12,3);line(17,8)
        case .more: break
        case .play:
            move(8,4.5); line(19,12); line(8,19.5); p.closeSubpath()
        case .device:
            p.addRoundedRect(in:CGRect(x:6,y:2.5,width:12,height:19),cornerSize:CGSize(width:2.5,height:2.5))
            move(10,5); line(14,5); move(10.5,18.7); line(13.5,18.7)
        case .warning:
            circle(12,12,9); move(12,7); line(12,12.5)
        case .reset:
            move(5.2,7.2); curve(20,12,10,0,20,4.5); curve(4.5,16.5,20,21,9,24)
            move(5.2,2.8); line(5.2,7.2); line(9.6,7.2)
        }
        let scale=min(rect.width,rect.height)/24
        return p.applying(CGAffineTransform(scaleX:scale,y:scale).concatenating(CGAffineTransform(translationX:rect.midX-12*scale,y:rect.midY-12*scale)))
    }
}

private struct ConsoleIconDots: Shape {
    let glyph: ConsoleGlyph
    func path(in rect:CGRect)->Path {
        var p=Path()
        func dot(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat) { p.addEllipse(in:CGRect(x:x-r,y:y-r,width:2*r,height:2*r)) }
        if glyph == .more { for x in [CGFloat(5),12,19] { dot(x,12,1.15) } }
        if glyph == .warning { dot(12,16.5,0.8) }; if glyph == .help {dot(12,17.5,0.8)}
        if glyph == .logs { for y in [CGFloat(5),12,19] { dot(5,y,1.5) } }
        let scale=min(rect.width,rect.height)/24
        return p.applying(CGAffineTransform(scaleX:scale,y:scale).concatenating(CGAffineTransform(translationX:rect.midX-12*scale,y:rect.midY-12*scale)))
    }
}
