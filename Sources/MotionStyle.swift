import SwiftUI

private struct MotionOverrideKey:EnvironmentKey {static let defaultValue:Bool? = nil}
extension EnvironmentValues {
    // Only the app-owned capture fixture sets this; the app follows the system by default.
    var motionReductionOverride:Bool? {
        get {self[MotionOverrideKey.self]}
        set {self[MotionOverrideKey.self]=newValue}
    }
}

@propertyWrapper struct MotionPreference:DynamicProperty {
    @Environment(\.accessibilityReduceMotion) private var systemReduced
    @Environment(\.motionReductionOverride) private var override
    var wrappedValue:Bool {override ?? systemReduced}
}

enum ConsoleMotion {
    static func change(_ reduced:Bool)->Animation {
        reduced ? .easeOut(duration:0.08):.timingCurve(0.16,1,0.3,1,duration:0.24)
    }
    static func feedback(_ reduced:Bool)->Animation {
        .easeOut(duration:reduced ? 0.08:0.13)
    }
    static func perform(_ reduced:Bool,_ action:()->Void) {
        withAnimation(change(reduced),action)
    }
    static func page(_ reduced:Bool)->AnyTransition {
        reduced ? .opacity:.asymmetric(
            insertion:.opacity.combined(with:.offset(x:7)),
            removal:.opacity)
    }
}

/// Only the painted label moves; its original hit rectangle stays in place.
struct QuietPressStyle:ButtonStyle {
    var hoverFeedback=true
    @MotionPreference private var reduced
    @Environment(\.isEnabled) private var enabled
    @State private var hovering=false
    func makeBody(configuration:Configuration)->some View {
        configuration.label
            .background(Color.white.opacity(enabled && hovering && hoverFeedback ? 0.035:0),in:RoundedRectangle(cornerRadius:7))
            .scaleEffect(enabled && configuration.isPressed && !reduced ? 0.98:1)
            .opacity(enabled && configuration.isPressed ? 0.78:1)
            .animation(ConsoleMotion.feedback(reduced),value:hovering)
            .animation(ConsoleMotion.feedback(reduced),value:configuration.isPressed)
            .contentShape(Rectangle())
            .onHover {hovering=$0}
    }
}

// Text-only actions keep their hit rectangle and glyph geometry fixed.
struct TextLinkFeedback:ViewModifier {
    var hovering:Bool
    var pressed:Bool
    @MotionPreference private var reduced
    @Environment(\.isEnabled) private var enabled
    func body(content:Content)->some View {
        content.foregroundStyle(enabled && hovering ? paper:dim)
            .opacity(!enabled ? 0.5:(pressed ? 0.72:1))
            .animation(ConsoleMotion.feedback(reduced),value:hovering)
            .animation(ConsoleMotion.feedback(reduced),value:pressed)
    }
}

struct QuietTextStyle:ButtonStyle {
    @State private var hovering=false
    func makeBody(configuration:Configuration)->some View {
        configuration.label
            .modifier(TextLinkFeedback(hovering:hovering,pressed:configuration.isPressed))
            .contentShape(Rectangle())
            .onHover {hovering=$0}
    }
}

/// The route selection button and trailing menu share one full-row hover surface.
struct RouteRowHover:ViewModifier {
    @MotionPreference private var reduced
    @State private var hovering=false
    func body(content:Content)->some View {
        content.background(Color.white.opacity(hovering ? 0.035:0),in:RoundedRectangle(cornerRadius:7))
            .contentShape(Rectangle())
            .animation(ConsoleMotion.feedback(reduced),value:hovering)
            .onHover {hovering=$0}
    }
}

struct QuietHover:ViewModifier {
    @MotionPreference private var reduced
    @Environment(\.isEnabled) private var enabled
    @State private var hovering=false
    func body(content:Content)->some View {
        content.overlay(RoundedRectangle(cornerRadius:6)
            .stroke(Color(red:0.94,green:0.82,blue:0.20).opacity(enabled && hovering ? 0.45:0),lineWidth:1)
            .allowsHitTesting(false))
            .animation(ConsoleMotion.feedback(reduced),value:hovering)
            .onHover {hovering=$0}
    }
}

struct InputFeedback:ViewModifier {
    var focused:Bool
    var invalid=false
    var idle=Color(red:0.94,green:0.82,blue:0.20).opacity(0.48)
    @MotionPreference private var reduced
    private let gold=Color(red:0.94,green:0.82,blue:0.20)
    func body(content:Content)->some View {
        content.background(gold.opacity(focused ? 0.035:0),in:RoundedRectangle(cornerRadius:6))
            .overlay(RoundedRectangle(cornerRadius:6)
                .stroke(invalid ? .orange:(focused ? gold:idle),lineWidth:focused ? 1.4:0.8)
                .allowsHitTesting(false))
            .animation(ConsoleMotion.feedback(reduced),value:focused)
            .animation(ConsoleMotion.feedback(reduced),value:invalid)
    }
}
