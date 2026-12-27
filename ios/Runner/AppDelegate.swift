import AVFoundation
import CryptoKit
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
    let channel = FlutterMethodChannel(
      name: "hakka/voice", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    let voice = VoicePractice()
    channel.setMethodCallHandler(voice.handle)
  }
}

private final class VoicePractice: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
  private let session = AVAudioSession.sharedInstance()
  private let file = FileManager.default.temporaryDirectory.appendingPathComponent("practice.m4a")
  private var recorder: AVAudioRecorder?
  private var player: AVAudioPlayer?
  private var speech: AVSpeechSynthesizer?
  private let unavailable = FlutterError(code: "unavailable", message: "無法播放本機華語語音", details: nil)
  private var playbackResult: FlutterResult?
  private var pendingStart: UUID?
  private var observers: [NSObjectProtocol] = []
  private let failure = FlutterError(code: "failed", message: "無法錄音或播放", details: nil)

  override init() {
    super.init()
    clear()
    let center = NotificationCenter.default
    observers.append(center.addObserver(
      forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
    ) { [weak self] _ in self?.clear() })
    observers.append(center.addObserver(
      forName: AVAudioSession.interruptionNotification, object: session, queue: .main
    ) { [weak self] note in
      if note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ==
          AVAudioSession.InterruptionType.began.rawValue {
        self?.clear()
      }
    })
  }

  deinit {
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
    clear()
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "packDirectory", "packSha256":
      DispatchQueue.global(qos: .utility).async {
        do {
          let directory = try Self.packDirectory()
          let value = call.method == "packDirectory"
            ? directory.path : try Self.packHash(call.arguments as? String, under: directory)
          DispatchQueue.main.async { result(value) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "pack_io", message: "無法存取語音包", details: nil))
          }
        }
      }
    case "clear":
      clear()
      result(nil)
    case "halt":
      finishPlayback()
      result(nil)
    case "start":
      guard pendingStart == nil, recorder == nil else { return result(failure) }
      finishPlayback()
      let token = UUID()
      pendingStart = token
      let permission: (Bool) -> Void = { granted in
        DispatchQueue.main.async {
          // The user may have left the card during the system permission prompt.
          guard self.pendingStart == token else { return result(self.failure) }
          self.pendingStart = nil
          guard granted else {
            return result(FlutterError(code: "denied", message: "未允許使用麥克風", details: nil))
          }
          self.start(result)
        }
      }
      if #available(iOS 17.0, *) {
        AVAudioApplication.requestRecordPermission(completionHandler: permission)
      } else {
        session.requestRecordPermission(permission)
      }
    case "stop":
      guard let recorder, recorder.isRecording else {
        clear()
        return result(failure)
      }
      recorder.stop()
      self.recorder = nil
      deactivate()
      result(nil)
    case "replay":
      play(file, result)
    case "speak":
      guard let text = call.arguments as? String,
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else { return result(unavailable) }
      speak(text, result)
    case "sample":
      guard let path = call.arguments as? String, path.hasPrefix("/") else { return result(failure) }
      play(URL(fileURLWithPath: path), result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func packDirectory() throws -> URL {
    let manager = FileManager.default
    let support = try manager.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    var directory = support.appendingPathComponent("voice-packs", isDirectory: true)
    try manager.createDirectory(at: directory, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try directory.setResourceValues(values)
    return directory.resolvingSymlinksInPath()
  }

  private static func packHash(_ path: String?, under directory: URL) throws -> String {
    guard let path, path.hasPrefix("/") else { throw CocoaError(.fileReadInvalidFileName) }
    let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
    guard url.path.hasPrefix(directory.path + "/"),
          try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
    else { throw CocoaError(.fileReadNoPermission) }
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    var hash = SHA256()
    while let data = try file.read(upToCount: 32768), !data.isEmpty {
      hash.update(data: data)
    }
    return hash.finalize().map { String(format: "%02x", $0) }.joined()
  }

  private func start(_ result: FlutterResult) {
    do {
      try session.setCategory(.playAndRecord, options: .defaultToSpeaker)
      try session.setActive(true)
      let recording = try AVAudioRecorder(url: file, settings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: 44100,
        AVNumberOfChannelsKey: 1,
      ])
      recorder = recording
      guard recording.record() else { throw CocoaError(.fileWriteUnknown) }
      result(nil)
    } catch {
      clear()
      deactivate()
      result(failure)
    }
  }

  private func speak(_ text: String, _ result: @escaping FlutterResult) {
    guard recorder == nil, pendingStart == nil else { return result(unavailable) }
    finishPlayback()
    let voices = AVSpeechSynthesisVoice.speechVoices()
    guard let voice = voices.first(where: { $0.language == "zh-TW" })
      ?? voices.first(where: { $0.language == "zh-CN" })
    else { return result(unavailable) }
    do {
      try session.setCategory(.playback)
      try session.setActive(true)
    } catch {
      deactivate()
      return result(unavailable)
    }
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = voice
    let synth = AVSpeechSynthesizer()
    synth.delegate = self
    speech = synth
    playbackResult = result
    synth.speak(utterance)
    // A missing or interrupted system voice can leave the queue waiting forever.
    DispatchQueue.main.asyncAfter(deadline: .now() + max(12, Double(text.count))) {
      [weak self, weak synth] in
      guard let self, let synth, self.speech === synth else { return }
      self.finishPlayback(self.unavailable)
    }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    if speech === synthesizer { finishPlayback() }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    if speech === synthesizer { finishPlayback(unavailable) }
  }

  private func play(_ url: URL, _ result: @escaping FlutterResult) {
    guard recorder == nil, pendingStart == nil else { return result(failure) }
    finishPlayback()
    do {
      let audio = try AVAudioPlayer(contentsOf: url)
      try session.setCategory(.playback)
      try session.setActive(true)
      audio.delegate = self
      guard audio.play() else { throw CocoaError(.fileReadCorruptFile) }
      player = audio
      playbackResult = result
    } catch {
      deactivate()
      result(failure)
    }
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    if player === self.player { finishPlayback(flag ? nil : failure) }
  }

  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    if player === self.player { finishPlayback(failure) }
  }

  private func deactivate() {
    try? session.setActive(false, options: .notifyOthersOnDeactivation)
  }

  private func finishPlayback(_ error: FlutterError? = nil) {
    guard playbackResult != nil else { return }
    player?.delegate = nil
    player?.stop()
    player = nil
    speech?.delegate = nil
    speech?.stopSpeaking(at: .immediate)
    speech = nil
    deactivate()
    let reply = playbackResult
    playbackResult = nil
    reply?(error)
  }

  private func clear() {
    pendingStart = nil
    finishPlayback()
    if let recorder {
      recorder.stop()
      self.recorder = nil
      deactivate()
    }
    try? FileManager.default.removeItem(at: file)
  }
}
