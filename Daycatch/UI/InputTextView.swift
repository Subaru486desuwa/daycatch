import SwiftUI

/// ③ 的多行输入框。用 NSTextView 而不是 TextEditor，才能控制焦点和全选，听写时也能跟着滚到最新一行
struct InputTextView: NSViewRepresentable {
    @Bindable var model: RecognitionModel
    var placeholder: String

    func makeCoordinator() -> Coordinator { Coordinator(model) }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = PlaceholderTextView(frame: .zero)
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.textContainer?.lineFragmentPadding = 0
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.typingAttributes = Self.attributes
        textView.autoresizingMask = .width
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? PlaceholderTextView else { return }
        textView.placeholder = placeholder
        textView.isEditable = model.voice == .off
        if textView.string != model.inputText {
            textView.textStorage?.setAttributedString(NSAttributedString(string: model.inputText, attributes: Self.attributes))
            textView.typingAttributes = Self.attributes
            textView.needsDisplay = true
            if !textView.isEditable { textView.scrollToEndOfDocument(nil) }
        }
        guard let request = model.inputRequest, request != context.coordinator.handled else { return }
        context.coordinator.handled = request
        DispatchQueue.main.async {
            guard let window = textView.window else { return }
            switch request.kind {
            case .focus:
                window.makeFirstResponder(textView)
                textView.moveToEndOfDocument(nil)
            case .selectAll:
                window.makeFirstResponder(textView)
                textView.selectAll(nil)
            case .blur:
                if window.firstResponder === textView { window.makeFirstResponder(nil) }
            }
        }
    }

    static let attributes: [NSAttributedString.Key: Any] = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 5
        return [.font: NSFont.systemFont(ofSize: 17), .foregroundColor: NSColor.black, .paragraphStyle: style]
    }()

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        private let model: RecognitionModel
        var handled: RecognitionModel.InputRequest?

        init(_ model: RecognitionModel) { self.model = model }

        func textDidChange(_ notification: Notification) {
            (notification.object as? NSTextView).map { model.inputText = $0.string }
        }
    }
}

final class PlaceholderTextView: NSTextView {
    var placeholder = "" { didSet { needsDisplay = true } }

    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty else { return }
        NSAttributedString(string: placeholder, attributes: InputTextView.attributes.merging([.foregroundColor: NSColor.gray]) { $1 }).draw(in: bounds)
    }
}
