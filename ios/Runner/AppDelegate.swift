import Flutter
import UIKit
import UserNotifications
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Show MediRemind dose reminders even while the app is open.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MediRemindOcr") {
      MedicineTextReader.register(messenger: registrar.messenger())
    }
  }
}

/// "Scan a medicine": reads printed text with Apple's on-device Vision framework.
/// Mirrors MainActivity.kt (ML Kit) on Android; both answer on "mediremind/ocr".
enum MedicineTextReader {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "mediremind/ocr", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "readLines" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let args = call.arguments as? [String: Any], let path = args["path"] as? String else {
        result(FlutterError(code: "bad_args", message: "Missing image path", details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let reply = readLines(path: path)
        DispatchQueue.main.async { result(reply) }
      }
    }
  }

  private static func readLines(path: String) -> Any {
    guard let image = UIImage(contentsOfFile: path), let cgImage = image.cgImage else {
      return FlutterError(code: "bad_image", message: "Could not open the photo", details: nil)
    }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    let handler = VNImageRequestHandler(
      cgImage: cgImage, orientation: orientation(of: image), options: [:])
    do {
      try handler.perform([request])
    } catch {
      return FlutterError(code: "ocr_failed", message: error.localizedDescription, details: nil)
    }
    let imageHeight = Double(max(image.size.width, image.size.height))
    let observations = request.results ?? []
    return observations.compactMap { observation -> [String: Any]? in
      guard let best = observation.topCandidates(1).first else { return nil }
      return ["text": best.string, "height": Double(observation.boundingBox.height) * imageHeight]
    }
  }

  private static func orientation(of image: UIImage) -> CGImagePropertyOrientation {
    switch image.imageOrientation {
    case .up: return .up
    case .down: return .down
    case .left: return .left
    case .right: return .right
    case .upMirrored: return .upMirrored
    case .downMirrored: return .downMirrored
    case .leftMirrored: return .leftMirrored
    case .rightMirrored: return .rightMirrored
    @unknown default: return .up
    }
  }
}
