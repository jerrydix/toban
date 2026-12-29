import SwiftUI
import TobanKit
import UIKit

/// A box for each character of an invite code, with a dash in the middle.
///
/// What people type into is a single field on top of the boxes, which cannot be
/// seen. So the keyboard, pasting and VoiceOver work as everywhere else.
struct InviteCodeField: View {
    @Binding var code: String
    let submit: () -> Void
    @State private var isEditing = false
    /// Boxes, and not bars, where there is more room than on a phone.
    @ScaledMetric(relativeTo: .title2) private var widest = 400

    /// Where the next character goes. The last box once all are full.
    private var next: Int { min(code.count, Invite.codeLength - 1) }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<Invite.codeLength, id: \.self) { index in
                if index == Invite.codeLength / 2 {
                    Text(verbatim: "–").font(.title3).foregroundStyle(.secondary)
                }
                box(index)
            }
        }
        .accessibilityHidden(true)
        .overlay { HiddenField(code: $code, isEditing: $isEditing, submit: submit) }
        .frame(maxWidth: widest)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func box(_ index: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let isNext = isEditing && index == next
        return Text(verbatim: index < code.count ? String(Array(code)[index]) : " ")
            .font(.title2.monospaced().weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(.row, in: shape)
            .overlay {
                shape.strokeBorder(isNext ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator), lineWidth: isNext ? 2 : 1)
            }
    }
}

/// From UIKit, because a `TextField` is only as high as its text, and moves the
/// cursor to where it is tapped.
private struct HiddenField: UIViewRepresentable {
    @Binding var code: String
    @Binding var isEditing: Bool
    let submit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let field = EndField()
        field.textColor = .clear
        field.tintColor = .clear
        field.keyboardType = .asciiCapable
        field.autocapitalizationType = .allCharacters
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.inlinePredictionType = .no
        field.smartInsertDeleteType = .no
        field.smartDashesType = .no
        field.returnKeyType = .join
        field.accessibilityLabel = String(localized: "Invite Code")
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.edited), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        field.isEnabled = context.environment.isEnabled
        if field.text != code { field.text = code }
    }

    /// All of the boxes.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextField, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: HiddenField

        init(_ parent: HiddenField) {
            self.parent = parent
        }

        @objc func edited(_ field: UITextField) {
            let code = Invite.entered(field.text ?? "", after: parent.code)
            if field.text != code { field.text = code }
            parent.code = code
        }

        func textFieldDidBeginEditing(_ field: UITextField) { parent.isEditing = true }
        func textFieldDidEndEditing(_ field: UITextField) { parent.isEditing = false }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            guard parent.code.count == Invite.codeLength else { return false }
            field.resignFirstResponder()
            parent.submit()
            return false
        }
    }
}

/// Always continues at the end.
private final class EndField: UITextField {
    override func closestPosition(to point: CGPoint) -> UITextPosition? { endOfDocument }
}
