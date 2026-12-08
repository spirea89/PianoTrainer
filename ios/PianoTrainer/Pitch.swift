import Foundation

// Audio taps may deliver fewer frames than requested. Keep a full analysis
// window across callbacks instead of rejecting each short microphone buffer.
struct PitchWindow {
 private var samples: [Float] = []
 private var rate: Double = 0
 mutating func append(_ incoming: [Float], rate: Double) -> [Float]? {
  if rate != self.rate { samples = []; self.rate = rate }
  samples.append(contentsOf: incoming)
  if samples.count > 8192 { samples.removeFirst(samples.count - 8192) }
  return samples.count == 8192 ? samples : nil
 }
}

enum Pitch {
 static func rms(_ samples: [Float]) -> Double {
  guard !samples.isEmpty else { return 0 }
  return sqrt(samples.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(samples.count))
 }
 static func decibels(_ rms: Double) -> Double { max(-80, min(0, 20 * log10(max(rms, 0.0001)))) }
 static func detect(_ samples: [Float], rate: Double) -> Double? {
  guard samples.count >= 2048, rate > 0 else { return nil }
  let step = max(1, Int(rate / 48000))
  let samples = stride(from: 0, to: samples.count, by: step).map { samples[$0] }
  let rate = rate / Double(step)
  let mean = samples.reduce(0.0) { $0 + Double($1) } / Double(samples.count)
  let s = samples.map { Double($0) - mean }
  guard sqrt(s.reduce(0) { $0 + $1 * $1 } / Double(s.count)) > 0.008 else { return nil }
  let first = max(2, Int(rate / 4500) - 1), last = min(s.count / 2, Int(rate / 25))
  guard last > first + 2 else { return nil }
  var c = [Double](repeating: 0, count: last + 1)
  for lag in first...last {
   var cross = 0.0, left = 0.0, right = 0.0
   for i in 0..<(s.count-lag) { let a = s[i], b = s[i+lag]; cross += a*b; left += a*a; right += b*b }
   c[lag] = cross / max(sqrt(left*right), 1e-12)
   // Stop once the first strong peak has both neighbors. There is no need
   // to calculate every remaining lag after finding a note.
   let peak = lag - 1
   if peak > first && c[peak] > 0.88 && c[peak] > c[peak-1] && c[peak] >= c[lag] {
    let d = c[peak-1] - 2*c[peak] + c[lag]
    let delta = abs(d) > 1e-12 ? 0.5*(c[peak-1]-c[lag])/d : 0
    return rate / (Double(peak)+delta)
   }
  }
  return nil
 }
}

