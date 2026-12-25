import AudioToolbox
import AVFoundation
import Foundation
import UIKit

final class AmbientAudioPlayer: NSObject {
  static let shared = AmbientAudioPlayer()

  private var player: AVAudioPlayer?
  private var currentVolume: Float = 0.7
  private var shouldResumeAfterInterruption = false

  private override init() {
    super.init()
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleAudioInterruption(_:)),
      name: AVAudioSession.interruptionNotification,
      object: AVAudioSession.sharedInstance()
    )
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  @objc private func handleAudioInterruption(_ notification: Notification) {
    guard let userInfo = notification.userInfo,
          let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
      return
    }
    switch type {
    case .began:
      shouldResumeAfterInterruption = (player?.isPlaying == true)
    case .ended:
      let optionsValue = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
      let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
      if shouldResumeAfterInterruption && options.contains(.shouldResume) {
        configureAudioSession(mixWithOthers: false)
        player?.play()
      }
      shouldResumeAfterInterruption = false
    @unknown default:
      break
    }
  }

  func playCompletionChime() {
    DispatchQueue.main.async {
      let generator = UINotificationFeedbackGenerator()
      generator.prepare()
      generator.notificationOccurred(.success)
    }

    configureAudioSession(mixWithOthers: true)
    AudioServicesPlaySystemSound(1007)
  }

  func setVolume(_ volume: Double) {
    let clamped = max(0.0, min(1.0, Float(volume)))
    currentVolume = clamped
    player?.volume = clamped
  }

  func start(mode: String, volume: Double = 0.7, customUri: String? = nil) {
    stop()
    currentVolume = max(0.0, min(1.0, Float(volume)))
    if mode == "off" { return }

    configureAudioSession(mixWithOthers: false)

    if mode == "custom" {
      if let uriString = customUri, !uriString.isEmpty {
        startCustomFile(uriString: uriString)
      }
      return
    }

    let wavData = buildAmbientWav(mode: mode)
    do {
      let audioPlayer = try AVAudioPlayer(data: wavData, fileTypeHint: AVFileType.wav.rawValue)
      audioPlayer.numberOfLoops = -1
      audioPlayer.volume = currentVolume
      audioPlayer.prepareToPlay()
      audioPlayer.play()
      player = audioPlayer
    } catch {
      stop()
    }
  }

  private func startCustomFile(uriString: String) {
    let url: URL?
    if uriString.hasPrefix("file://") {
      url = URL(string: uriString)
    } else if uriString.hasPrefix("/") {
      url = URL(fileURLWithPath: uriString)
    } else {
      url = URL(string: uriString)
    }
    guard let fileUrl = url, FileManager.default.fileExists(atPath: fileUrl.path) else {
      return
    }

    do {
      let audioPlayer = try AVAudioPlayer(contentsOf: fileUrl)
      audioPlayer.numberOfLoops = -1
      audioPlayer.volume = currentVolume
      audioPlayer.prepareToPlay()
      audioPlayer.play()
      player = audioPlayer
    } catch {
      stop()
    }
  }

  func stop() {
    shouldResumeAfterInterruption = false
    player?.stop()
    player = nil
  }

  private func configureAudioSession(mixWithOthers: Bool) {
    do {
      let session = AVAudioSession.sharedInstance()
      let options: AVAudioSession.CategoryOptions = mixWithOthers ? [.mixWithOthers] : []
      try session.setCategory(.playback, mode: .default, options: options)
      try session.setActive(true)
    } catch {
      // Ignore audio session activation errors in simulator/tests.
    }
  }

  private func buildAmbientWav(mode: String) -> Data {
    let sampleRate = 16000
    let durationSec: Int
    switch mode {
    case "lofi":
      durationSec = 8
    case "fireplace", "forest":
      durationSec = 4
    default:
      durationSec = 2
    }
    let sampleCount = sampleRate * durationSec
    var pcm = [Int16](repeating: 0, count: sampleCount)
    let twoPi = 2.0 * Double.pi

    switch mode {
    case "rain":
      var rng = SeededRandom(seed: 42)
      var filtered = 0.0
      for i in 0..<sampleCount {
        let white = rng.nextDouble(min: -1.0, max: 1.0)
        filtered = (filtered + 0.05 * white) / 1.05
        pcm[i] = clampSample(filtered * 4600.0)
      }
    case "fireplace":
      var rng = SeededRandom(seed: 77)
      var filtered = 0.0
      var crackle = 0.0
      for i in 0..<sampleCount {
        let white = rng.nextDouble(min: -1.0, max: 1.0)
        filtered = (filtered + 0.03 * white) / 1.03
        if rng.nextInt(bound: 950) == 0 {
          crackle = rng.nextDouble(min: 0.25, max: 0.9)
        }
        let pop = crackle * rng.nextDouble(min: -1.0, max: 1.0)
        crackle *= 0.985
        let mixed = filtered * 5200.0 + pop * 3600.0
        pcm[i] = clampSample(mixed)
      }
    case "forest":
      var rng = SeededRandom(seed: 91)
      var filtered = 0.0
      for i in 0..<sampleCount {
        let t = Double(i) / Double(sampleRate)
        let white = rng.nextDouble(min: -1.0, max: 1.0)
        filtered = (filtered + 0.035 * white) / 1.035
        let breeze = 0.6 + 0.4 * sin(twoPi * 0.25 * t)
        var bird = 0.0
        let cycle = t.truncatingRemainder(dividingBy: 4.0)
        if (cycle > 0.7 && cycle < 0.92) || (cycle > 1.05 && cycle < 1.24) {
          let local = cycle < 1.0 ? (cycle - 0.7) : (cycle - 1.05)
          let env = max(0.0, min(1.0, sin(Double.pi * (local / 0.22))))
          let freq = 1850.0 + 420.0 * sin(local * 18.0)
          bird = 2200.0 * env * sin(twoPi * freq * t)
        }
        let mixed = filtered * 3800.0 * breeze + bird
        pcm[i] = clampSample(mixed)
      }
    case "lofi":
      let chords: [[Double]] = [
        [174.61, 220.00, 261.63, 329.63],
        [164.81, 196.00, 246.94, 293.66],
        [146.83, 174.61, 220.00, 261.63],
        [130.81, 164.81, 196.00, 246.94],
      ]
      let samplesPerChord = sampleRate * 2
      for i in 0..<sampleCount {
        let chordIdx = (i / samplesPerChord) % chords.count
        let localT = Double(i % samplesPerChord) / Double(sampleRate)
        let attack = max(0.0, min(1.0, localT / 0.16))
        let release = max(0.0, min(1.0, (2.0 - localT) / 0.35))
        let env = attack * release
        let notes = chords[chordIdx]
        var sum = 0.0
        for f in notes {
          sum += sin(twoPi * f * localT) + 0.15 * sin(twoPi * (f * 2.0) * localT)
        }
        pcm[i] = clampSample((sum / Double(notes.count)) * env * 3400.0)
      }
    default:
      for i in 0..<sampleCount {
        let t = Double(i) / Double(sampleRate)
        let s = 0.6 * sin(twoPi * 220.0 * t) + 0.4 * sin(twoPi * 330.0 * t)
        pcm[i] = clampSample(s * 1800.0)
      }
    }

    return wrapPcmAsWav(pcm: pcm, sampleRate: sampleRate)
  }

  private func clampSample(_ value: Double) -> Int16 {
    let clamped = max(-32767.0, min(32767.0, value))
    return Int16(clamped)
  }

  private func wrapPcmAsWav(pcm: [Int16], sampleRate: Int) -> Data {
    let numChannels: UInt16 = 1
    let bitsPerSample: UInt16 = 16
    let dataSize = UInt32(pcm.count * 2)
    let byteRate = UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8)
    let blockAlign = numChannels * (bitsPerSample / 8)

    var data = Data(capacity: 44 + pcm.count * 2)
    data.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // "RIFF"
    appendLE(&data, UInt32(36) + dataSize)
    data.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // "WAVE"
    data.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt "
    appendLE(&data, UInt32(16))                       // PCM chunk size
    appendLE(&data, UInt16(1))                        // Audio format = PCM
    appendLE(&data, numChannels)
    appendLE(&data, UInt32(sampleRate))
    appendLE(&data, byteRate)
    appendLE(&data, blockAlign)
    appendLE(&data, bitsPerSample)
    data.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // "data"
    appendLE(&data, dataSize)

    pcm.withUnsafeBytes { rawBuffer in
      data.append(contentsOf: rawBuffer)
    }
    return data
  }

  private func appendLE<T: FixedWidthInteger>(_ data: inout Data, _ value: T) {
    var little = value.littleEndian
    withUnsafeBytes(of: &little) { bytes in
      data.append(contentsOf: bytes)
    }
  }
}

private struct SeededRandom {
  private var state: UInt64

  init(seed: UInt64) {
    self.state = seed == 0 ? 1 : seed
  }

  mutating func nextUInt64() -> UInt64 {
    state = state &* 6364136223846793005 &+ 1442695040888963407
    return state
  }

  mutating func nextDouble(min: Double, max: Double) -> Double {
    let unit = Double(nextUInt64() >> 11) / Double(1 << 53)
    return min + (max - min) * unit
  }

  mutating func nextInt(bound: Int) -> Int {
    guard bound > 0 else { return 0 }
    return Int(nextUInt64() % UInt64(bound))
  }
}
