import Flutter
import UIKit
import WebKit

final class WordRecallViewFactory: NSObject, FlutterPlatformViewFactory {
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    return FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let params = args as? [String: Any]
    let urlString = (params?["url"] as? String) ?? "https://wordrecalluz.netlify.app/"
    return WordRecallPlatformView(frame: frame, initialUrl: urlString)
  }
}

final class WordRecallPlatformView: NSObject, FlutterPlatformView {
  private let webView: WKWebView

  init(frame: CGRect, initialUrl: String) {
    let config = WKWebViewConfiguration()
    config.allowsInlineMediaPlayback = true
    config.defaultWebpagePreferences.allowsContentJavaScript = true
    webView = WKWebView(frame: frame, configuration: config)
    webView.backgroundColor = .systemBackground
    webView.allowsBackForwardNavigationGestures = true
    super.init()

    if let url = URL(string: initialUrl) {
      webView.load(URLRequest(url: url))
    }
  }

  func view() -> UIView {
    return webView
  }
}
