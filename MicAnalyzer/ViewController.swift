//
//  ViewController.swift
//  MicAnalyzer
//
//  Created by Renán Díaz Reyes on 5/26/17.
//  Copyright © 2017 Renán Díaz Reyes. All rights reserved.
//
//  Updated for AudioKit 5.x - December 2024
//

import UIKit
import AVFoundation
import AudioKit
import SoundpipeAudioKit

class ViewController: UIViewController {

  @IBOutlet weak var frequencyLabel: UILabel!
  @IBOutlet weak var amplitudeLabel: UILabel!
  @IBOutlet weak var noteNameWithSharpsLabel: UILabel!
  @IBOutlet weak var noteNameWithFlatsLabel: UILabel!
  @IBOutlet var audioInputPlot: UIView!
  @IBOutlet weak var label: UILabel!

  // MARK: - AudioKit 5 Properties

  private let engine = AudioEngine()
  private var mic: AudioEngine.InputNode?
  private var silence: Fader?
  private var pitchTap: PitchTap?

  // MARK: - Timer Management

  private var updateTimer: Timer?

  // MARK: - Tracking Data

  private var currentFrequency: Float = 0.0
  private var currentAmplitude: Float = 0.0

  // MARK: - Music Theory Constants

  let noteFrequencies = [16.3516, 17.3239, 18.3540, 19.4454, 20.6017, 21.8268, 23.1247, 24.4997, 25.9565, 27.5000, 29.1352, 30.8677]
  let noteNamesWithSharps = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
  let noteNamesWithFlats = ["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"]
  var quantityPerNotes = [String: Int]()
  var totalQuantity = 0
  var scale = ""
  let majorScale = [true, false, true, false, true, true, false, true, false, true, false, true]
  let naturalMinorScale = [true, false, true, true, false, true, false, true, true, false, true, false]
  let harmonicMinorScale = [true, false, true, true, false, true, false, true, true, false, false, true]
  let melodicMinorScale = [true, false, true, true, false, true, false, true, false, true, false, true]

  // MARK: - Waveform View

  private var waveformView: WaveformView?

  // MARK: - Lifecycle

  override func viewDidLoad() {
    super.viewDidLoad()
    setupWaveformView()
    requestMicrophonePermission()
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    startAudioProcessing()
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    stopAudioProcessing()
  }

  // MARK: - Waveform Setup

  private func setupWaveformView() {
    let waveform = WaveformView(frame: audioInputPlot.bounds)
    waveform.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    waveform.backgroundColor = .clear
    audioInputPlot.addSubview(waveform)
    waveformView = waveform
  }

  // MARK: - Microphone Permission

  private func requestMicrophonePermission() {
    AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
      DispatchQueue.main.async {
        if granted {
          self?.setupAudioKit()
        } else {
          self?.showMicrophonePermissionAlert()
        }
      }
    }
  }

  private func showMicrophonePermissionAlert() {
    let alert = UIAlertController(
      title: "Microphone Access Required",
      message: "Please enable microphone access in Settings to use this app.",
      preferredStyle: .alert
    )
    alert.addAction(UIAlertAction(title: "Open Settings", style: .default) { _ in
      if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(settingsURL)
      }
    })
    alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
    present(alert, animated: true)
  }

  // MARK: - AudioKit 5 Setup

  private func setupAudioKit() {
    guard let input = engine.input else {
      showAudioSetupErrorAlert()
      return
    }

    mic = input

    // Create a silent output to prevent feedback
    silence = Fader(input, gain: 0)
    engine.output = silence

    // Set up pitch tracking
    pitchTap = PitchTap(input) { [weak self] pitch, amplitude in
      self?.currentFrequency = pitch[0]
      self?.currentAmplitude = amplitude[0]
    }
  }

  private func showAudioSetupErrorAlert() {
    let alert = UIAlertController(
      title: "Audio Setup Failed",
      message: "Unable to access microphone input. Please check your device settings.",
      preferredStyle: .alert
    )
    alert.addAction(UIAlertAction(title: "OK", style: .default))
    present(alert, animated: true)
  }

  // MARK: - Audio Processing Lifecycle

  private func startAudioProcessing() {
    guard mic != nil else { return }

    do {
      try engine.start()
      pitchTap?.start()
      startUpdateTimer()
    } catch {
      print("AudioKit failed to start: \(error.localizedDescription)")
    }
  }

  private func stopAudioProcessing() {
    updateTimer?.invalidate()
    updateTimer = nil
    pitchTap?.stop()
    engine.stop()
  }

  private func startUpdateTimer() {
    updateTimer = Timer.scheduledTimer(
      timeInterval: 0.1,
      target: self,
      selector: #selector(updateUI),
      userInfo: nil,
      repeats: true
    )
  }

  // MARK: - UI Updates

  @objc func updateUI() {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }

      let amplitude = self.currentAmplitude
      let frequency = self.currentFrequency

      // Update waveform visualization
      self.waveformView?.updateAmplitude(CGFloat(amplitude))

      if amplitude > 0.1 {
        self.frequencyLabel.text = String(format: "%0.2fHz", frequency)

        var normalizedFreq = frequency
        while normalizedFreq > Float(self.noteFrequencies[self.noteFrequencies.count - 1]) {
          normalizedFreq /= 2.0
        }
        while normalizedFreq < Float(self.noteFrequencies[0]) {
          normalizedFreq *= 2.0
        }

        var minDistance: Float = 10_000.0
        var index = 0

        for i in 0..<self.noteFrequencies.count {
          let distance = fabsf(Float(self.noteFrequencies[i]) - normalizedFreq)
          if distance < minDistance {
            index = i
            minDistance = distance
          }
        }
        if index == self.noteFrequencies.count - 1 {
          let distance = fabsf(Float(self.noteFrequencies[0]) - normalizedFreq / 2.0)
          if distance < minDistance {
            normalizedFreq /= 2.0
            index = 0
            minDistance = distance
          }
        }
        let octave = Int(log2f(frequency / normalizedFreq))
        self.noteNameWithSharpsLabel.text = "\(self.noteNamesWithSharps[index])\(octave)"
        self.noteNameWithFlatsLabel.text = "\(self.noteNamesWithFlats[index])\(octave)"
        self.totalQuantity += 1
        if self.quantityPerNotes[self.noteNamesWithSharps[index]] == nil {
          self.quantityPerNotes[self.noteNamesWithSharps[index]] = 1
        } else {
          self.quantityPerNotes[self.noteNamesWithSharps[index]]! += 1
        }
        if self.totalQuantity % 100 == 0 {
          self.determineType()
        }
      }
      self.amplitudeLabel.text = String(format: "%0.2f", amplitude)
    }
  }

  // MARK: - Actions

  @IBAction func changeFrequency(_ sender: UISlider) {
    silence?.gain = sender.value
  }

  @IBAction func micSwitch(_ sender: UISwitch) {
    if sender.isOn {
      do {
        try engine.start()
        pitchTap?.start()
      } catch {
        print("Failed to restart engine: \(error)")
      }
    } else {
      pitchTap?.stop()
      engine.stop()
      totalQuantity = 0
      quantityPerNotes = [String: Int]()
    }
  }

  // MARK: - Scale Detection

  func determineType() {
    guard !quantityPerNotes.isEmpty else { return }

    let descSortedArray = quantityPerNotes.sorted(by: { $0.1 > $1.1 })
    let trimmedArray = descSortedArray.prefix(7)
    var sortedStringArray = [String]()
    for note in trimmedArray {
      sortedStringArray.append(note.key)
    }
    var scaleDict = [String: Bool]()
    for noteName in noteNamesWithSharps {
      scaleDict[noteName] = sortedStringArray.contains(noteName)
    }
    var sortedScale = scaleDict.sorted(by: { $0.0 < $1.0 })
    var hasToContinue = true
    scale = ""
    var count = 0
    while hasToContinue {
      count += 1
      if sortedScale[0].value {
        let root = sortedScale[0].key
        var steps = [Bool]()
        for note in sortedScale {
          steps.append(note.value)
        }
        var isMajor = true
        var isNaturalMinor = true
        var isHarmonicMinor = true
        var isMelodicMinor = true
        for (index, step) in steps.enumerated() {
          isMajor = isMajor ? step == majorScale[index] : false
          isNaturalMinor = isNaturalMinor ? step == naturalMinorScale[index] : false
          isHarmonicMinor = isHarmonicMinor ? step == harmonicMinorScale[index] : false
          isMelodicMinor = isMelodicMinor ? step == melodicMinorScale[index] : false
        }
        switch true {
        case isMajor:
          addScale(name: "\(root) Major")
        case isNaturalMinor:
          addScale(name: "\(root) Natural minor")
        case isHarmonicMinor:
          addScale(name: "\(root) Harmonic minor")
        case isMelodicMinor:
          addScale(name: "\(root) Melodic minor")
        default:
          addScale(name: "")
        }
      }
      if count == 12 {
        hasToContinue = false
        addScale(name: "Listening...")
      }
      sortedScale.insert(sortedScale.popLast()!, at: 0)
    }
    label.text = scale
  }

  func addScale(name: String) {
    if scale == "" {
      scale = name
    } else if name != "" {
      if name == "Listening..." {
        totalQuantity = 0
        quantityPerNotes = [String: Int]()
      } else {
        scale = "\(scale) or \(name)"
      }
    }
  }
}

// MARK: - WaveformView

/// A simple UIKit waveform visualization view
class WaveformView: UIView {

  private var amplitudeHistory: [CGFloat] = []
  private let maxSamples = 100

  func updateAmplitude(_ amplitude: CGFloat) {
    amplitudeHistory.append(amplitude)
    if amplitudeHistory.count > maxSamples {
      amplitudeHistory.removeFirst()
    }
    setNeedsDisplay()
  }

  override func draw(_ rect: CGRect) {
    guard let context = UIGraphicsGetCurrentContext() else { return }
    guard !amplitudeHistory.isEmpty else { return }

    context.setFillColor(UIColor.black.cgColor)
    context.fill(rect)

    let path = UIBezierPath()
    let midY = rect.height / 2
    let stepX = rect.width / CGFloat(maxSamples)

    // Draw mirrored waveform
    path.move(to: CGPoint(x: 0, y: midY))

    for (index, amplitude) in amplitudeHistory.enumerated() {
      let x = CGFloat(index) * stepX
      let scaledAmplitude = amplitude * midY * 2
      path.addLine(to: CGPoint(x: x, y: midY - scaledAmplitude))
    }

    // Mirror bottom half
    for (index, amplitude) in amplitudeHistory.enumerated().reversed() {
      let x = CGFloat(index) * stepX
      let scaledAmplitude = amplitude * midY * 2
      path.addLine(to: CGPoint(x: x, y: midY + scaledAmplitude))
    }

    path.close()

    context.setFillColor(UIColor.systemBlue.cgColor)
    context.addPath(path.cgPath)
    context.fillPath()
  }
}
