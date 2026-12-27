import AVFoundation
import Foundation
import Observation

@Observable
@MainActor
final class SpeechController: NSObject, AVSpeechSynthesizerDelegate {
  var isSpeaking = false
  var isPaused = false
  var rate: Float = AVSpeechUtteranceDefaultSpeechRate
  var currentBlockIndex: Int?

  private var synthesizer: AVSpeechSynthesizer?
  private var blocks: [String] = []
  private var onBlockChange: ((Int?) -> Void)?

  override init() {
    super.init()
  }

  private func ensureSynthesizer() -> AVSpeechSynthesizer {
    if let synthesizer {
      return synthesizer
    }
    let created = AVSpeechSynthesizer()
    created.delegate = self
    synthesizer = created
    return created
  }

  func start(blocks: [String], onBlockChange: @escaping (Int?) -> Void) {
    stop()
    let cleaned = blocks.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    guard !cleaned.isEmpty else { return }
    self.blocks = cleaned
    self.onBlockChange = onBlockChange
    isSpeaking = true
    isPaused = false
    speakBlock(at: 0)
  }

  func togglePause() {
    guard isSpeaking else { return }
    if isPaused {
      synthesizer?.continueSpeaking()
      isPaused = false
    } else {
      synthesizer?.pauseSpeaking(at: .word)
      isPaused = true
    }
  }

  func stop() {
    synthesizer?.stopSpeaking(at: .immediate)
    isSpeaking = false
    isPaused = false
    currentBlockIndex = nil
    onBlockChange?(nil)
    blocks = []
  }

  func setRate(_ newRate: Float) {
    rate = min(max(newRate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
  }

  private func speakBlock(at index: Int) {
    guard index < blocks.count else {
      stop()
      return
    }
    currentBlockIndex = index
    onBlockChange?(index)
    let utterance = AVSpeechUtterance(string: blocks[index])
    utterance.rate = rate
    ensureSynthesizer().speak(utterance)
  }

  nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    Task { @MainActor [weak self] in
      guard let self, self.isSpeaking else { return }
      let next = (self.currentBlockIndex ?? -1) + 1
      self.speakBlock(at: next)
    }
  }
}
