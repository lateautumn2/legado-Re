import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let readerPlatform = FlutterMethodChannel(
      name: "io.legado.reader_app/reader_platform",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    readerPlatform.setMethodCallHandler { call, result in
      if call.method == "getAppVersion" {
        result(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        return
      }
      guard call.method == "setKeepScreenOn" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let enabled = call.arguments as? Bool else {
        result(FlutterError(code: "invalid_args", message: "Expected a Bool", details: nil))
        return
      }
      UIApplication.shared.isIdleTimerDisabled = enabled
      result(nil)
    }
  }
}
