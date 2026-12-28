import UIKit

/// What a control shows, as the Dart side sends it (lib/native/controls.dart).
typealias NativeState = [String: Any]

/// One of Apple's own controls. They look like the iOS version they run on,
/// which Flutter's do not. Nothing in this file knows about Flutter.
protocol NativeControl: UIView {
  /// Called when the user does something with it.
  var onEvent: ((Any?) -> Void)? { get set }
  func show(_ state: NativeState, animated: Bool)
}

extension UIColor {
  convenience init?(argb: Any?) {
    guard let argb = argb as? Int else { return nil }
    self.init(
      red: CGFloat(argb >> 16 & 0xff) / 255,
      green: CGFloat(argb >> 8 & 0xff) / 255,
      blue: CGFloat(argb & 0xff) / 255,
      alpha: 1)
  }
}

final class NativeSwitch: UIView, NativeControl {
  var onEvent: ((Any?) -> Void)?
  private let toggle = UISwitch()

  override init(frame: CGRect) {
    super.init(frame: frame)
    // Its size depends on the iOS version, so it keeps its own.
    toggle.translatesAutoresizingMaskIntoConstraints = false
    addSubview(toggle)
    NSLayoutConstraint.activate([
      toggle.trailingAnchor.constraint(equalTo: trailingAnchor),
      toggle.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
    toggle.addAction(
      UIAction { [weak self] _ in self?.onEvent?(self?.toggle.isOn) }, for: .valueChanged)
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  func show(_ state: NativeState, animated: Bool) {
    toggle.accessibilityLabel = state["label"] as? String
    toggle.onTintColor = UIColor(argb: state["tint"])
    if let on = state["on"] as? Bool, on != toggle.isOn {
      toggle.setOn(on, animated: animated)
    }
  }
}

/// A glass button, or one that opens a menu if it has options.
final class NativeButton: UIView, NativeControl {
  var onEvent: ((Any?) -> Void)?
  private let button = UIButton(type: .system)

  override init(frame: CGRect) {
    super.init(frame: frame)
    button.frame = bounds
    button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    addSubview(button)
    button.addAction(
      UIAction { [weak self] _ in self?.onEvent?(nil) }, for: .primaryActionTriggered)
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  func show(_ state: NativeState, animated: Bool) {
    let prominent = state["prominent"] as? Bool == true
    let title = state["title"] as? String
    let tint = UIColor(argb: state["tint"])

    var look: UIButton.Configuration
    if #available(iOS 26.0, *) {
      look = prominent ? .prominentGlass() : .glass()
    } else {
      look = prominent ? .filled() : .gray()
    }
    look.cornerStyle = .capsule
    look.contentInsets = .zero
    if let symbol = state["symbol"] as? String {
      look.image = UIImage(systemName: symbol)
      look.preferredSymbolConfigurationForImage = .init(
        pointSize: prominent ? 22 : 18, weight: .medium)
    }
    look.title = title
    look.titleLineBreakMode = .byTruncatingTail
    look.titleTextAttributesTransformer = .init { old in
      var new = old
      // lib/native/controls.dart measures the text in this size.
      new.font = .systemFont(ofSize: 17, weight: prominent ? .semibold : .medium)
      return new
    }
    if prominent {
      look.baseBackgroundColor = tint
      look.baseForegroundColor = UIColor(argb: state["onTint"])
    } else {
      // Icons stay neutral, as in Apple's apps. Words need to look tappable.
      look.baseForegroundColor = title == nil ? .label : tint
    }
    button.configuration = look
    button.accessibilityLabel = state["label"] as? String

    let options = state["options"] as? [NativeState] ?? []
    button.showsMenuAsPrimaryAction = !options.isEmpty
    button.menu =
      options.isEmpty
      ? nil : .options(options, chosen: nil) { [weak self] in self?.onEvent?($0) }
  }
}

/// The bar at the bottom that switches between pages.
final class NativeTabBar: UIView, NativeControl, UITabBarDelegate {
  var onEvent: ((Any?) -> Void)?
  private let bar = UITabBar()
  private var titles: [String] = []

  /// The floating bar is 62 points high, at the top of the 83 that Flutter
  /// leaves for it, so it is clear of the home indicator already. It asks the
  /// view around it, and squeezes itself into what is left if it hears of that.
  override var safeAreaInsets: UIEdgeInsets {
    if #available(iOS 26.0, *) { return .zero }
    return super.safeAreaInsets
  }

  override init(frame: CGRect) {
    super.init(frame: frame)
    bar.frame = bounds
    bar.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    bar.delegate = self
    addSubview(bar)
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  func show(_ state: NativeState, animated: Bool) {
    bar.tintColor = UIColor(argb: state["tint"])
    let items = state["items"] as? [NativeState] ?? []
    let newTitles = items.map { $0["title"] as? String ?? "" }
    if newTitles != titles {
      titles = newTitles
      bar.items = items.enumerated().map { index, item in
        UITabBarItem(
          title: newTitles[index],
          image: UIImage(systemName: item["symbol"] as? String ?? ""), tag: index)
      }
    }
    let chosen = state["chosen"] as? Int ?? 0
    if let all = bar.items, all.indices.contains(chosen), bar.selectedItem != all[chosen] {
      bar.selectedItem = all[chosen]
    }
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    onEvent?(item.tag)
  }
}

extension UIMenu {
  /// [chosen] gets a tick. Without it there are no ticks at all.
  static func options(
    _ options: [NativeState], chosen: Int?, then: @escaping (Int) -> Void
  ) -> UIMenu {
    UIMenu(
      children: options.enumerated().map { index, option in
        UIAction(
          title: option["title"] as? String ?? "",
          subtitle: option["hint"] as? String,
          image: (option["symbol"] as? String).flatMap { UIImage(systemName: $0) },
          state: index == chosen ? .on : .off
        ) { _ in then(index) }
      })
  }
}
