import Flutter
import PhotosUI
import UIKit
import UniformTypeIdentifiers
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UNUserNotificationCenterDelegate {
  private static let channelName = "uz.sokinfokus/app_blocker"
  private static let webViewType = "uz.sokinfokus/wordrecall_webview"
  private static let prefsPrefix = "sokin_fokus_"
  private static let keyManualPackages = "sokin_fokus_manual_packages"
  private static let keyManualEndMillis = "sokin_fokus_manual_end_millis"
  private static let keyManualTitle = "sokin_fokus_manual_title"
  private static let keyScheduleEnabled = "sokin_fokus_schedule_enabled"
  private static let keyScheduleStart = "sokin_fokus_schedule_start"
  private static let keyScheduleEnd = "sokin_fokus_schedule_end"
  private static let keySchedulePackages = "sokin_fokus_schedule_packages"
  private static let keyBlockedAttempts = "sokin_fokus_blocked_attempts"
  private static let sessionNotificationId = "sokin_fokus_session_complete"

  private var methodChannel: FlutterMethodChannel?
  private var pendingImageResult: FlutterResult?
  private var pendingAudioResult: FlutterResult?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SokinFokusNative") else {
      return
    }

    registrar.register(
      WordRecallViewFactory(),
      withId: Self.webViewType
    )

    let channel = FlutterMethodChannel(
      name: Self.channelName,
      binaryMessenger: registrar.messenger()
    )
    methodChannel = channel

    channel.setMethodCallHandler { [weak self] call, result in
      self?.handleMethodCall(call, result: result)
    }
  }

  // Show local notifications as banners even while app is open.
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .sound, .badge])
  }

  private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "getStorageDir":
      result(resolveStorageDirectory().path)

    case "checkPermissions":
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        let notifGranted =
          settings.authorizationStatus == .authorized ||
          settings.authorizationStatus == .provisional ||
          settings.authorizationStatus == .ephemeral
        DispatchQueue.main.async {
          result([
            "isNativeIOS": true,
            "notificationsGranted": notifGranted,
            "screenTimeSupported": false,
            "screenTimeAuthorized": false,
            "accessibilityGranted": false,
            "usageStatsGranted": false,
            "overlayGranted": false,
            "batteryUnrestricted": true,
          ])
        }
      }

    case "requestNotificationPermission":
      requestNotificationPermission { granted in
        result(granted)
      }

    case "requestAccessibilityPermission",
         "requestUsageStatsPermission",
         "requestOverlayPermission",
         "requestBatteryOptimization",
         "openOtherPermissions":
      result(nil)

    case "openAppSettings":
      if let url = URL(string: UIApplication.openSettingsURLString) {
        DispatchQueue.main.async {
          UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
      }
      result(nil)

    case "startBlocking":
      let packages = args?["packages"] as? [String] ?? []
      let durationSeconds = args?["durationSeconds"] as? Int ?? 0
      let taskTitle = args?["taskTitle"] as? String ?? "Fokus sessiyasi"
      startManualBlocking(packages: packages, durationSeconds: durationSeconds, taskTitle: taskTitle)
      result(nil)

    case "stopBlocking":
      stopManualBlocking()
      result(nil)

    case "setScheduleRule":
      let enabled = args?["enabled"] as? Bool ?? false
      let startMinutes = args?["startMinutes"] as? Int ?? (9 * 60)
      let endMinutes = args?["endMinutes"] as? Int ?? (11 * 60)
      let packages = args?["packages"] as? [String] ?? []
      let defaults = UserDefaults.standard
      defaults.set(enabled, forKey: Self.keyScheduleEnabled)
      defaults.set(startMinutes, forKey: Self.keyScheduleStart)
      defaults.set(endMinutes, forKey: Self.keyScheduleEnd)
      defaults.set(packages, forKey: Self.keySchedulePackages)
      result(nil)

    case "getBlockedAttemptsCount":
      result(UserDefaults.standard.integer(forKey: Self.keyBlockedAttempts))

    case "playCompletionChime":
      AmbientAudioPlayer.shared.playCompletionChime()
      result(nil)

    case "startAmbientSound":
      let mode = args?["mode"] as? String ?? "calm"
      let volume = args?["volume"] as? Double ?? 0.7
      let customUri = args?["customUri"] as? String
      AmbientAudioPlayer.shared.start(mode: mode, volume: volume, customUri: customUri)
      result(nil)

    case "setAmbientVolume":
      let volume = args?["volume"] as? Double ?? 0.7
      AmbientAudioPlayer.shared.setVolume(volume)
      result(nil)

    case "stopAmbientSound":
      AmbientAudioPlayer.shared.stop()
      result(nil)

    case "showReminderNotification":
      let title = args?["title"] as? String ?? "Vazifa vaqti keldi"
      let body = args?["body"] as? String ?? "Fokus sessiyasini boshlash mumkin"
      showReminderNotification(title: title, body: body)
      result(nil)

    case "openExternalUrl":
      if let urlString = args?["url"] as? String,
         !urlString.isEmpty,
         let url = URL(string: urlString) {
        DispatchQueue.main.async {
          UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
      }
      result(nil)

    case "pickAndCompressImage":
      presentImagePicker(result: result)

    case "pickAudioTrack":
      presentAudioPicker(result: result)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func resolveStorageDirectory() -> URL {
    let fileManager = FileManager.default
    let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
      ?? fileManager.temporaryDirectory
    let dir = appSupport.appendingPathComponent("SokinFokus", isDirectory: true)
    if !fileManager.fileExists(atPath: dir.path) {
      try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    return dir
  }

  private func startManualBlocking(packages: [String], durationSeconds: Int, taskTitle: String) {
    guard durationSeconds > 0 else { return }
    let endMillis = Int64(Date().timeIntervalSince1970 * 1000.0) + Int64(durationSeconds) * 1000
    let defaults = UserDefaults.standard
    defaults.set(packages, forKey: Self.keyManualPackages)
    defaults.set(endMillis, forKey: Self.keyManualEndMillis)
    defaults.set(taskTitle, forKey: Self.keyManualTitle)

    // Schedule local completion notification so the user gets alerted even when the app is backgrounded.
    requestNotificationPermission { granted in
      guard granted else { return }
      let content = UNMutableNotificationContent()
      content.title = "Fokus sessiyasi yakunlandi"
      content.body = "\"\(taskTitle)\" uchun belgilangan vaqt tugadi. Zo'r natija!"
      content.sound = .default

      let trigger = UNTimeIntervalNotificationTrigger(
        timeInterval: max(1, TimeInterval(durationSeconds)),
        repeats: false
      )
      let request = UNNotificationRequest(
        identifier: Self.sessionNotificationId,
        content: content,
        trigger: trigger
      )
      let center = UNUserNotificationCenter.current()
      center.removePendingNotificationRequests(withIdentifiers: [Self.sessionNotificationId])
      center.add(request, withCompletionHandler: nil)
    }
  }

  private func stopManualBlocking() {
    let defaults = UserDefaults.standard
    defaults.set([String](), forKey: Self.keyManualPackages)
    defaults.set(Int64(0), forKey: Self.keyManualEndMillis)
    UNUserNotificationCenter.current()
      .removePendingNotificationRequests(withIdentifiers: [Self.sessionNotificationId])
  }

  private func requestNotificationPermission(completion: @escaping (Bool) -> Void) {
    let center = UNUserNotificationCenter.current()
    center.getNotificationSettings { settings in
      switch settings.authorizationStatus {
      case .authorized, .provisional, .ephemeral:
        DispatchQueue.main.async { completion(true) }
      case .notDetermined:
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
          DispatchQueue.main.async { completion(granted) }
        }
      default:
        DispatchQueue.main.async { completion(false) }
      }
    }
  }

  private func showReminderNotification(title: String, body: String) {
    requestNotificationPermission { granted in
      guard granted else { return }
      let content = UNMutableNotificationContent()
      content.title = title
      content.body = body
      content.sound = .default

      let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
      let request = UNNotificationRequest(
        identifier: "sokin_fokus_reminder_5051",
        content: content,
        trigger: trigger
      )
      UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }
  }

  private func topViewController() -> UIViewController? {
    let activeScene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
      ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first

    var controller = activeScene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
      ?? activeScene?.windows.first?.rootViewController

    while let presented = controller?.presentedViewController {
      controller = presented
    }
    return controller
  }

  private func presentImagePicker(result: @escaping FlutterResult) {
    pendingImageResult?(nil)
    pendingImageResult = result

    DispatchQueue.main.async { [weak self] in
      guard let self = self, let presenter = self.topViewController() else {
        self?.pendingImageResult = nil
        result(nil)
        return
      }

      var config = PHPickerConfiguration()
      config.filter = .images
      config.selectionLimit = 1
      let picker = PHPickerViewController(configuration: config)
      picker.delegate = self
      presenter.present(picker, animated: true)
    }
  }

  private func presentAudioPicker(result: @escaping FlutterResult) {
    pendingAudioResult?(nil)
    pendingAudioResult = result

    DispatchQueue.main.async { [weak self] in
      guard let self = self, let presenter = self.topViewController() else {
        self?.pendingAudioResult = nil
        result(nil)
        return
      }

      let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.audio], asCopy: true)
      picker.allowsMultipleSelection = false
      picker.delegate = self
      presenter.present(picker, animated: true)
    }
  }

  private func compressImage(_ image: UIImage, fileName: String, originalBytes: Int) -> [String: Any]? {
    let maxDim: CGFloat = 1024
    let width = image.size.width
    let height = image.size.height
    let maxSide = max(width, height)
    let targetImage: UIImage

    if maxSide > maxDim, maxSide > 0 {
      let scale = maxDim / maxSide
      let newSize = CGSize(width: max(1, (width * scale).rounded()), height: max(1, (height * scale).rounded()))
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1.0
      let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
      targetImage = renderer.image { _ in
        image.draw(in: CGRect(origin: .zero, size: newSize))
      }
    } else {
      targetImage = image
    }

    guard let jpegData = targetImage.jpegData(compressionQuality: 0.78) else {
      return nil
    }

    return [
      "bytes": FlutterStandardTypedData(bytes: jpegData),
      "mimeType": "image/jpeg",
      "fileName": fileName,
      "originalBytes": originalBytes > 0 ? originalBytes : jpegData.count,
    ]
  }
}

extension AppDelegate: PHPickerViewControllerDelegate {
  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)

    guard let callback = pendingImageResult else { return }
    pendingImageResult = nil

    guard let item = results.first else {
      callback(nil)
      return
    }

    let provider = item.itemProvider
    guard provider.canLoadObject(ofClass: UIImage.self) else {
      callback(nil)
      return
    }

    let suggestedName = (provider.suggestedName?.isEmpty == false ? provider.suggestedName! : "image") + ".jpg"

    provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] rawData, _ in
      let originalBytes = rawData?.count ?? 0
      if let data = rawData, let image = UIImage(data: data) {
        let payload = self?.compressImage(image, fileName: suggestedName, originalBytes: originalBytes)
        DispatchQueue.main.async {
          callback(payload)
        }
        return
      }

      provider.loadObject(ofClass: UIImage.self) { object, _ in
        guard let image = object as? UIImage else {
          DispatchQueue.main.async { callback(nil) }
          return
        }
        let payload = self?.compressImage(image, fileName: suggestedName, originalBytes: originalBytes)
        DispatchQueue.main.async {
          callback(payload)
        }
      }
    }
  }
}

extension AppDelegate: UIDocumentPickerDelegate {
  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let callback = pendingAudioResult
    pendingAudioResult = nil
    callback?(nil)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let callback = pendingAudioResult else { return }
    pendingAudioResult = nil

    guard let sourceUrl = urls.first else {
      callback(nil)
      return
    }

    let fileManager = FileManager.default
    let audioDir = resolveStorageDirectory().appendingPathComponent("custom_audio", isDirectory: true)
    if !fileManager.fileExists(atPath: audioDir.path) {
      try? fileManager.createDirectory(at: audioDir, withIntermediateDirectories: true)
    }

    let fileName = sourceUrl.lastPathComponent.isEmpty ? "Musiqa.mp3" : sourceUrl.lastPathComponent
    let destUrl = audioDir.appendingPathComponent(fileName)

    do {
      if fileManager.fileExists(atPath: destUrl.path) {
        try fileManager.removeItem(at: destUrl)
      }
      try fileManager.copyItem(at: sourceUrl, to: destUrl)
      callback([
        "title": fileName,
        "uri": destUrl.absoluteString,
      ])
    } catch {
      callback([
        "title": fileName,
        "uri": sourceUrl.absoluteString,
      ])
    }
  }
}
