import Flutter
import UIKit

/// Makes the native controls, menus and alerts available to lib/native/.
enum NativeBridge {
  static func register(with registrar: FlutterPluginRegistrar) {
    let messenger = registrar.messenger()
    let controls: [String: () -> NativeControl] = [
      "toban/switch": { NativeSwitch() },
      "toban/button": { NativeButton() },
      "toban/tabs": { NativeTabBar() },
    ]
    for (id, make) in controls {
      registrar.register(
        NativeViewFactory(id: id, messenger: messenger, make: make), withId: id)
    }
    FlutterMethodChannel(name: "toban/overlays", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard let page = registrar.viewController, let state = call.arguments as? NativeState
        else { return result(FlutterMethodNotImplemented) }
        switch call.method {
        case "menu": menu(state, on: page, result: result)
        case "alert": alert(state, on: page, result: result)
        default: result(FlutterMethodNotImplemented)
        }
      }
  }

  private static func menu(
    _ state: NativeState, on page: UIViewController, result: @escaping FlutterResult
  ) {
    guard #available(iOS 17.4, *), let place = state["place"] as? [Double], place.count == 4
    else { return result(FlutterMethodNotImplemented) }
    NativeMenu.open(
      state["options"] as? [NativeState] ?? [], chosen: state["chosen"] as? Int,
      at: CGRect(x: place[0], y: place[1], width: place[2], height: place[3]),
      in: page.view, dark: state["dark"] as? Bool == true
    ) {
      switch $0 {
      case .chosen(let index): result(index)
      case .dismissed: result(nil)
      case .failed: result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func alert(
    _ state: NativeState, on page: UIViewController, result: @escaping FlutterResult
  ) {
    var top = page
    while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
    NativeAlert.show(state, on: top) { button, text in
      result(["button": button, "text": text as Any])
    }
  }
}

private final class NativeViewFactory: NSObject, FlutterPlatformViewFactory {
  private let id: String
  private let messenger: FlutterBinaryMessenger
  private let make: () -> NativeControl

  init(id: String, messenger: FlutterBinaryMessenger, make: @escaping () -> NativeControl) {
    self.id = id
    self.messenger = messenger
    self.make = make
  }

  func create(
    withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?
  ) -> FlutterPlatformView {
    NativeView(
      control: make(),
      channel: FlutterMethodChannel(name: "\(id)/\(viewId)", binaryMessenger: messenger),
      state: args)
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

private final class NativeView: NSObject, FlutterPlatformView {
  private let control: NativeControl
  private let box: UIView
  private let channel: FlutterMethodChannel

  init(control: NativeControl, channel: FlutterMethodChannel, state: Any?) {
    self.control = control
    self.box = Box(around: control)
    self.channel = channel
    super.init()

    show(state, animated: false)
    control.onEvent = { [weak self] in self?.channel.invokeMethod("event", arguments: $0) }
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
    guard let state = state as? NativeState else { return }
    // The theme picked in the app can differ from the one of the phone.
    control.overrideUserInterfaceStyle = state["dark"] as? Bool == true ? .dark : .light
    control.show(state, animated: animated)
  }
}

/// Flutter cuts off what goes beyond the view, but glass has a shadow and grows
/// when touched. So the view is larger than the control, by as much on each side
/// as lib/native/native_view.dart makes it.
private final class Box: UIView {
  private static let room: CGFloat = 16
  private let control: UIView

  init(around control: UIView) {
    self.control = control
    super.init(frame: .zero)
    addSubview(control)
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  override func layoutSubviews() {
    super.layoutSubviews()
    control.frame = bounds.insetBy(dx: Self.room, dy: Self.room)
  }
}
