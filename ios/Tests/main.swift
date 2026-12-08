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
if failures > 0 { exit(1) }
print("Passed 18 pitch checks")
