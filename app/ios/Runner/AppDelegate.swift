import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let speechSynthesizer = AVSpeechSynthesizer()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SilahTts") {
      let ttsChannel = FlutterMethodChannel(
        name: "silah/tts",
        binaryMessenger: registrar.messenger()
      )
      ttsChannel.setMethodCallHandler { [weak self] call, result in
        guard let self = self else {
          result(false)
          return
        }
        switch call.method {
        case "speak":
          let args = call.arguments as? [String: Any]
          let title = (args?["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
          let body = (args?["body"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
          let text = (args?["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
          var parts: [String] = []
          if !title.isEmpty { parts.append(title) }
          if !body.isEmpty && body != title { parts.append(body) }
          if parts.isEmpty && !text.isEmpty { parts.append(text) }
          if !parts.isEmpty {
            self.speakParts(parts)
          }
          result(true)
        case "stop":
          self.speechSynthesizer.stopSpeaking(at: .immediate)
          result(true)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  private func speakParts(_ parts: [String]) {
    let audioSession = AVAudioSession.sharedInstance()
    try? audioSession.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
    try? audioSession.setActive(true)

    speechSynthesizer.stopSpeaking(at: .immediate)
    for (index, part) in parts.enumerated() {
      let utterance = AVSpeechUtterance(string: part)
      let hasTamil = part.unicodeScalars.contains { scalar in
        scalar.value >= 0x0B80 && scalar.value <= 0x0BFF
      }
      if hasTamil, let tamilVoice = AVSpeechSynthesisVoice(language: "ta-IN") {
        utterance.voice = tamilVoice
      }
      if index > 0 {
        utterance.preUtteranceDelay = 0.25
      }
      speechSynthesizer.speak(utterance)
    }
  }
}
