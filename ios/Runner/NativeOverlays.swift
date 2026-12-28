import UIKit

/// A menu that opens from any place on the screen, such as a row of a list that
/// Flutter has drawn. It belongs to an invisible button that is there only as
/// long as the menu is.
@available(iOS 17.4, *)
final class NativeMenu: UIButton {
  enum Result {
    case chosen(Int)
    case dismissed
    /// Nothing has opened, so the app has to ask in another way.
    case failed
  }

  private var done: ((Result) -> Void)?
  private var opened = false

  static func open(
    _ options: [NativeState], chosen: Int?, at place: CGRect, in view: UIView, dark: Bool,
    done: @escaping (Result) -> Void
  ) {
    let button = NativeMenu(frame: place)
    button.done = done
    button.overrideUserInterfaceStyle = dark ? .dark : .light
    button.isAccessibilityElement = false
    button.showsMenuAsPrimaryAction = true
    button.menu = .options(options, chosen: chosen) { [weak button] in
      button?.finish(.chosen($0))
    }
    view.addSubview(button)
    button.performPrimaryAction()
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak button] in
      guard let button, !button.opened else { return }
      button.finish(.failed)
      button.removeFromSuperview()
    }
  }

  private func finish(_ result: Result) {
    done?(result)
    done = nil
  }

  /// At the end of the row, where the current choice is.
  override func menuAttachmentPoint(for configuration: UIContextMenuConfiguration) -> CGPoint {
    let atLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
    return CGPoint(x: atLeft ? 16 : bounds.maxX - 16, y: bounds.midY)
  }

  override func contextMenuInteraction(
    _ interaction: UIContextMenuInteraction,
    willDisplayMenuFor configuration: UIContextMenuConfiguration,
    animator: UIContextMenuInteractionAnimating?
  ) {
    super.contextMenuInteraction(
      interaction, willDisplayMenuFor: configuration, animator: animator)
    opened = true
  }

  override func contextMenuInteraction(
    _ interaction: UIContextMenuInteraction,
    willEndFor configuration: UIContextMenuConfiguration,
    animator: UIContextMenuInteractionAnimating?
  ) {
    super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
    isUserInteractionEnabled = false
    // The button has to stay until the menu has closed towards it. By then a
    // choice has been passed on, or is about to be.
    let gone = {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
        self.finish(.dismissed)
        self.removeFromSuperview()
      }
    }
    if let animator { animator.addCompletion(gone) } else { gone() }
  }
}

enum NativeAlert {
  /// Calls [done] with the number of the button and the text of the field, if
  /// there is one.
  static func show(
    _ state: NativeState, on page: UIViewController,
    done: @escaping (_ button: Int, _ text: String?) -> Void
  ) {
    let alert = UIAlertController(
      title: state["title"] as? String, message: state["message"] as? String,
      preferredStyle: .alert)
    alert.overrideUserInterfaceStyle = state["dark"] as? Bool == true ? .dark : .light
    alert.view.tintColor = UIColor(argb: state["tint"])

    if let field = state["field"] as? NativeState {
      alert.addTextField {
        $0.placeholder = field["hint"] as? String
        if field["email"] as? Bool == true {
          $0.keyboardType = .emailAddress
          $0.textContentType = .emailAddress
          $0.autocapitalizationType = .none
          $0.autocorrectionType = .no
        }
      }
    }
    for (index, button) in (state["buttons"] as? [NativeState] ?? []).enumerated() {
      let style: UIAlertAction.Style =
        switch button["style"] as? String {
        case "cancel": .cancel
        case "destructive": .destructive
        default: .default
        }
      let action = UIAlertAction(title: button["title"] as? String, style: style) {
        [weak alert] _ in done(index, alert?.textFields?.first?.text)
      }
      alert.addAction(action)
      if style == .default { alert.preferredAction = action }
    }
    page.present(alert, animated: true)
  }
}
