import SwiftUI
import AppKit

private let inputInk=NSColor(calibratedRed:0.94,green:0.94,blue:0.90,alpha:1)
private let inputGold=NSColor(calibratedRed:0.94,green:0.82,blue:0.20,alpha:1)
private let inputDim=NSColor(calibratedRed:0.65,green:0.69,blue:0.67,alpha:1)

// One persistent native editor renders both focused and unfocused values.
struct LatinInput:NSViewRepresentable {
    @Binding var text:String
    var size:CGFloat
    var placeholder:String
    var label:String
    var onFocusChange:(Bool)->Void = {_ in}
    @Environment(\.isEnabled) private var enabled
    func makeCoordinator()->Coordinator {Coordinator(self)}
    func makeNSView(context:Context)->LatinInputHost {
        let host=LatinInputHost()
        host.editor.delegate=context.coordinator
        host.editor.onFocusChange={ [weak coordinator=context.coordinator] focused in
            DispatchQueue.main.async { [weak coordinator] in coordinator?.parent.onFocusChange(focused) }
        }
        context.coordinator.host=host
        return host
    }
    func updateNSView(_ host:LatinInputHost,context:Context) {
        context.coordinator.parent=self
        let editor=host.editor
        let font=ConsoleFonts.latinNS(size)
        editor.font=font
        editor.textColor=enabled ? inputInk:inputDim
        editor.insertionPointColor=inputGold
        editor.selectedTextAttributes=[.backgroundColor:inputGold.withAlphaComponent(0.28),.foregroundColor:inputInk]
        editor.typingAttributes=[.font:font,.foregroundColor:inputInk]
        editor.isEditable=enabled;editor.isSelectable=enabled
        editor.setAccessibilityLabel(label)
        editor.placeholder=placeholder
        if editor.string != text {
            let selection=editor.selectedRange()
            editor.string=text
            let start=min(selection.location,text.utf16.count)
            editor.setSelectedRange(NSRange(location:start,length:min(selection.length,text.utf16.count-start)))
        }
        host.needsLayout=true
        editor.invalidateTextContainerOrigin()
        editor.needsDisplay=true
    }
    final class Coordinator:NSObject,NSTextViewDelegate {
        var parent:LatinInput
        weak var host:LatinInputHost?
        init(_ parent:LatinInput) {self.parent=parent}
        func textDidChange(_ notification:Notification) {
            guard let editor=notification.object as? NSTextView else {return}
            parent.text=editor.string;host?.needsLayout=true
        }
        func textView(_ textView:NSTextView,doCommandBy command:Selector)->Bool {
            switch command {
            case #selector(NSResponder.insertTab(_:)):
                textView.window?.selectNextKeyView(textView);return true
            case #selector(NSResponder.insertBacktab(_:)):
                textView.window?.selectPreviousKeyView(textView);return true
            case #selector(NSResponder.insertNewline(_:)):
                textView.window?.makeFirstResponder(nil);return true
            default:return false
            }
        }
        func textView(_ textView:NSTextView,shouldChangeTextIn affectedCharRange:NSRange,replacementString:String?)->Bool {
            guard let replacementString else {return true}
            return !replacementString.contains(where:{$0.isNewline || $0 == "\t"})
        }
    }
}

final class LatinInputHost:NSView {
    let storage=NSTextStorage()
    let editor:StableLatinTextView
    private let scroll=NSScrollView()
    override init(frame:NSRect) {
        let manager=NSLayoutManager()
        let container=NSTextContainer(containerSize:NSSize(width:1_000_000,height:1_000_000))
        container.lineFragmentPadding=0
        container.widthTracksTextView=false;container.heightTracksTextView=false
        manager.usesFontLeading=false;manager.addTextContainer(container)
        editor=StableLatinTextView(frame:.zero,textContainer:container)
        super.init(frame:frame)
        storage.addLayoutManager(manager)
        editor.isRichText=false;editor.importsGraphics=false;editor.allowsUndo=true
        editor.drawsBackground=false;editor.textContainerInset = .zero
        editor.isHorizontallyResizable=true;editor.isVerticallyResizable=false
        editor.minSize = .zero;editor.maxSize=NSSize(width:1_000_000,height:1_000_000)
        editor.isAutomaticQuoteSubstitutionEnabled=false
        editor.isAutomaticDashSubstitutionEnabled=false
        editor.isAutomaticTextReplacementEnabled=false
        editor.isAutomaticSpellingCorrectionEnabled=false
        editor.isContinuousSpellCheckingEnabled=false
        editor.smartInsertDeleteEnabled=false
        scroll.drawsBackground=false;scroll.contentView.drawsBackground=false
        scroll.borderType = .noBorder
        scroll.hasHorizontalScroller=false;scroll.hasVerticalScroller=false
        scroll.horizontalScrollElasticity = .none;scroll.verticalScrollElasticity = .none
        scroll.documentView=editor
        addSubview(scroll)
    }
    required init?(coder:NSCoder) {fatalError("init(coder:) has not been implemented")}
    override func layout() {
        super.layout()
        scroll.frame=bounds
        if let manager=editor.layoutManager,let container=editor.textContainer {
            manager.ensureLayout(for:container)
            let width=max(bounds.width,ceil(manager.usedRect(for:container).width)+6)
            editor.frame=NSRect(x:0,y:0,width:width,height:bounds.height)
        }
        editor.invalidateTextContainerOrigin()
    }
}

final class StableLatinTextView:NSTextView {
    var placeholder=""
    var onFocusChange:(Bool)->Void = {_ in}
    override func becomeFirstResponder()->Bool {
        let accepted=super.becomeFirstResponder()
        if accepted {onFocusChange(true)}
        return accepted
    }
    override func resignFirstResponder()->Bool {
        let accepted=super.resignFirstResponder()
        if accepted {onFocusChange(false)}
        return accepted
    }
    override var textContainerOrigin:NSPoint {
        guard let font else {return super.textContainerOrigin}
        var baseline=font.ascender
        if let manager=layoutManager,manager.numberOfGlyphs > 0 {
            baseline=manager.lineFragmentRect(forGlyphAt:0,effectiveRange:nil).minY+manager.location(forGlyphAt:0).y
        }
        return NSPoint(x:2,y:bounds.height/2-baseline+font.capHeight/2)
    }
    override func draw(_ dirtyRect:NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty,!placeholder.isEmpty,let font else {return}
        let storage=NSTextStorage(string:placeholder,attributes:[.font:font,.foregroundColor:inputDim])
        let manager=NSLayoutManager();manager.usesFontLeading=false
        let container=NSTextContainer(containerSize:NSSize(width:1_000_000,height:1_000_000))
        container.lineFragmentPadding=0
        storage.addLayoutManager(manager);manager.addTextContainer(container)
        manager.ensureLayout(for:container)
        let range=manager.glyphRange(for:container)
        guard range.length > 0 else {return}
        let baseline=manager.location(forGlyphAt:0).y
        manager.drawGlyphs(forGlyphRange:range,at:NSPoint(x:2,y:bounds.height/2-baseline+font.capHeight/2))
    }
    override func drawInsertionPoint(in rect:NSRect,color:NSColor,turnedOn flag:Bool) {
        var caret=rect
        caret.origin.y=max(1,caret.minY)
        caret.size.height=max(1,min(caret.height,bounds.height-1-caret.minY))
        super.drawInsertionPoint(in:caret,color:inputGold,turnedOn:flag)
    }
}
