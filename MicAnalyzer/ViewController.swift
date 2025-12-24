//
//  ViewController.swift
//  MicAnalyzer
//
//  Created by Renán Díaz Reyes on 5/26/17.
//  Copyright © 2017 Renán Díaz Reyes. All rights reserved.
//

import UIKit
import AudioKit
import AVFoundation

class ViewController: UIViewController {

  @IBOutlet weak var frequencyLabel: UILabel!
  @IBOutlet weak var amplitudeLabel: UILabel!
  @IBOutlet weak var noteNameWithSharpsLabel: UILabel!
  @IBOutlet weak var noteNameWithFlatsLabel: UILabel!
  @IBOutlet var audioInputPlot: EZAudioPlot!
  @IBOutlet weak var label: UILabel!

  var mic: AKMicrophone!
  var tracker: AKFrequencyTracker!
  var silence: AKBooster!

  // MARK: - Timer Management
  private var updateTimer: Timer?
  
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
  
  func setupMicPlot() {
    let plot = AKNodeOutputPlot(mic, frame: audioInputPlot.bounds)
    plot.plotType = .rolling
    plot.shouldFill = true
    plot.shouldMirror = true
    plot.color = UIColor.blue
    audioInputPlot.addSubview(plot)
  }

  override func viewDidLoad() {
    super.viewDidLoad()

    requestMicrophonePermission()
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

  private func setupAudioKit() {
    do {
      AKSettings.audioInputEnabled = true
      mic = AKMicrophone()
      tracker = AKFrequencyTracker(mic)
      silence = AKBooster(tracker, gain: 0)
    } catch {
      print("AudioKit setup failed: \(error.localizedDescription)")
      showAudioSetupErrorAlert()
    }
  }

  private func showAudioSetupErrorAlert() {
    let alert = UIAlertController(
      title: "Audio Setup Failed",
      message: "Unable to initialize audio. Please restart the app.",
      preferredStyle: .alert
    )
    alert.addAction(UIAlertAction(title: "OK", style: .default))
    present(alert, animated: true)
  }
  
  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)

    startAudioProcessing()
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)

    stopAudioProcessing()
  }

  // MARK: - Audio Processing Lifecycle

  private func startAudioProcessing() {
    guard mic != nil else { return }

    do {
      AudioKit.output = silence
      try AudioKit.start()
      setupMicPlot()
      startUpdateTimer()
    } catch {
      print("AudioKit failed to start: \(error.localizedDescription)")
    }
  }

  private func stopAudioProcessing() {
    updateTimer?.invalidate()
    updateTimer = nil

    do {
      try AudioKit.stop()
    } catch {
      print("AudioKit failed to stop: \(error.localizedDescription)")
    }
  }

  private func startUpdateTimer() {
    updateTimer = Timer.scheduledTimer(
      timeInterval: 0.1,
      target: self,
      selector: #selector(ViewController.updateUI),
      userInfo: nil,
      repeats: true
    )
  }
  
  @objc func updateUI() {
    guard let tracker = tracker else { return }

    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }

      let amplitude = tracker.amplitude
      let frequency = tracker.frequency

      if amplitude > 0.1 {
        self.frequencyLabel.text = String(format: "%0.2fHz", frequency)

        var normalizedFreq = Float(frequency)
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
        let octave = Int(log2f(Float(frequency) / normalizedFreq))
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
    mic?.volume = sender.value
  }

  @IBAction func micSwitch(_ sender: UISwitch) {
    guard let mic = mic else { return }

    if sender.isOn {
      mic.start()
    } else {
      mic.stop()
      totalQuantity = 0
      quantityPerNotes = [String: Int]()
    }
  }
  
  func determineType() {
    let descSortedArray = quantityPerNotes.sorted(by: {$0.1 > $1.1})
    print(descSortedArray)
    print("Most repeated: \(descSortedArray[0])")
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
    print(sortedScale)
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
        print(steps)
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

