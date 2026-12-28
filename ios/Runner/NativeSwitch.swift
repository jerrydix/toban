import Flutter
import UIKit

/// Apple's own switch, for lib/widgets/native_switch.dart. Flutter only draws
/// the one of older iOS versions; this one always looks like the iOS it is on.
final class NativeSwitchFactory: NSObject, FlutterPlatformViewFactory {
  static let id = "toban/switch"

  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
  }

  func create(
    withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?
  ) -> FlutterPlatformView {
    NativeSwitch(
      channel: FlutterMethodChannel(
        name: "\(Self.id)/\(viewId)", binaryMessenger: messenger),
      state: args)
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

private final class NativeSwitch: NSObject, FlutterPlatformView {
  private let box = UIView()
  private let toggle = UISwitch()
  private let channel: FlutterMethodChannel

  init(channel: FlutterMethodChannel, state: Any?) {
    self.channel = channel
    super.init()

    // Its size depends on the iOS version, so it keeps its own.
    toggle.translatesAutoresizingMaskIntoConstraints = false
    box.addSubview(toggle)
    NSLayoutConstraint.activate([
      toggle.trailingAnchor.constraint(equalTo: box.trailingAnchor),
      toggle.centerYAnchor.constraint(equalTo: box.centerYAnchor),
    ])

    show(state, animated: false)
    toggle.addAction(
      UIAction { [weak self] _ in
        guard let self else { return }
        self.channel.invokeMethod("changed", arguments: self.toggle.isOn)
      }, for: .valueChanged)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "show" else { return result(FlutterMethodNotImplemented) }
      self?.show(call.arguments, animated: true)
      result(nil)
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView { box }

  private func show(_ state: Any?, animated: Bool) {
    guard let state = state as? [String: Any] else { return }
    // The theme picked in the app can differ from the one of the phone.
    box.overrideUserInterfaceStyle = state["dark"] as? Bool == true ? .dark : .light
    toggle.accessibilityLabel = state["label"] as? String
    if let argb = state["color"] as? Int {
      toggle.onTintColor = UIColor(
        red: CGFloat(argb >> 16 & 0xff) / 255,
        green: CGFloat(argb >> 8 & 0xff) / 255,
        blue: CGFloat(argb & 0xff) / 255,
        alpha: 1)
    }
    if let on = state["on"] as? Bool, on != toggle.isOn {
      toggle.setOn(on, animated: animated)
    }
  }
}
