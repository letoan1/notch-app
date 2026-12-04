import SwiftUI

/// Handle editing commands on the actual single-line AppKit field editor.
struct TeamComposerField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let reference: Reference
    let command: (NSTextView, Selector) -> Bool

    final class Reference {
        weak var field: NSTextField?
        var editor: NSTextView? { field?.currentEditor() as? NSTextView }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: TeamComposerField
        init(_ parent: TeamComposerField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSTextField { parent.text = field.stringValue }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard !textView.hasMarkedText() else { return false }
            return parent.command(textView, selector)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.maximumNumberOfLines = 1
        field.cell?.usesSingleLineMode = true
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.delegate = context.coordinator
        reference.field = field
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        field.placeholderString = placeholder
        field.textColor = .white
        let base = NSFont.systemFont(ofSize: 12)
        if Theme.isPixel { field.font = NSFont(name: "VT323", size: 16.8) ?? base }
        else if Theme.isVanGogh, let serif = base.fontDescriptor.withDesign(.serif) {
            field.font = NSFont(descriptor: serif, size: 12)
        } else { field.font = base }
        if field.stringValue != text { field.stringValue = text }
    }
}
