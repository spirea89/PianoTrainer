import Foundation

var failures = 0
func check(_ condition: Bool, _ label: String) {
 if !condition { print("FAIL: \(label)"); failures += 1 }
}
for rate in [44100.0, 48000.0] {
 for midi in [21, 36, 48, 60, 69, 84, 96, 108] {
  let hz = 440 * pow(2, Double(midi-69)/12)
  let samples = (0..<8192).map { Float(0.2*sin(2*Double.pi*hz*Double($0)/rate)) }
  let result = Pitch.detect(samples, rate: rate)
  check(result != nil && abs(1200*log2((result ?? 1)/hz)) < 25, "MIDI \(midi) at \(rate): \(String(describing: result))")
 }
}
check(Pitch.detect([Float](repeating: 0, count: 8192), rate: 48000) == nil, "Silence")
check(Pitch.detect([], rate: 48000) == nil, "Empty buffer")
var window = PitchWindow()
let a4 = (0..<8192).map { Float(0.1 * sin(2 * Double.pi * 440 * Double($0) / 48000)) }
for chunk in 0..<7 {
 check(window.append(Array(a4[(chunk*1024)..<((chunk+1)*1024)]), rate: 48000) == nil, "Wait for complete window \(chunk)")
}
let accumulated = window.append(Array(a4[7168..<8192]), rate: 48000)
let streamed = accumulated.flatMap { Pitch.detect($0, rate: 48000) }
check(streamed != nil && abs((streamed ?? 0) - 440) < 2, "Detect A4 from 1024-frame callbacks")
check(window.append([Float](repeating: 0, count: 1024), rate: 44100) == nil, "Reset window when sample rate changes")
check(Pitch.rms([]) == 0, "Empty input level")
check(Pitch.decibels(0) == -80, "Silent meter floor")
check(abs(Pitch.decibels(0.1) + 20) < 0.001, "Meter decibel conversion")
check(Pitch.decibels(2) == 0, "Meter upper bound")
if failures > 0 { exit(1) }
print("Passed 31 pitch, streaming-buffer, and microphone-level checks")
