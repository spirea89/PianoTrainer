import Foundation

// Shared, forgiving settings. Keep pitch tolerance below half a semitone so
// the neighboring piano key is still a wrong answer.
enum Recognition {
 static let minimumRMS = 0.002
 static let cents = 48.0
 static let matchingFrames = 2
 static let windowSize = 4096
}
struct PitchWindow {
 private var samples: [Float] = []
 private var rate: Double = 0
 mutating func append(_ incoming: [Float], rate: Double) -> [Float]? {
  if rate != self.rate { samples = []; self.rate = rate }
  samples.append(contentsOf: incoming)
  if samples.count > Recognition.windowSize { samples.removeFirst(samples.count - Recognition.windowSize) }
  return samples.count == Recognition.windowSize ? samples : nil
 }
}

// A fresh attack lets repeated notes pass without waiting for a piano's long
// acoustic decay to become completely silent. A held steady note is not an attack.
struct NoteAttack {
 private var previous = 0.0
 private var elapsed = 1.0
 mutating func update(rms: Double, duration: Double) -> Bool {
  elapsed += duration
  let attack = rms > Recognition.minimumRMS && rms > max(0.001, previous) * 1.8 && elapsed > 0.15
  previous = rms
  if attack { elapsed = 0 }
  return attack
 }
}

enum Pitch {
 static func rms(_ samples: [Float]) -> Double {
  guard !samples.isEmpty else { return 0 }
  return sqrt(samples.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(samples.count))
 }
 static func decibels(_ rms: Double) -> Double { max(-80, min(0, 20 * log10(max(rms, 0.0001)))) }
 static func detect(_ samples: [Float], rate: Double) -> Double? {
  guard samples.count >= 2048, rate > 0, rms(samples) >= Recognition.minimumRMS else { return nil }
  // Search a small, averaged signal, then refine at the original sample rate.
  // This keeps analysis responsive in Xcode's unoptimized Debug builds too.
  let step = max(1, Int(rate / 16000))
  var s: [Double] = []
  for start in stride(from: 0, through: samples.count-step, by: step) {
   var sum = 0.0
   for j in 0..<step { sum += Double(samples[start+j]) }
   s.append(sum / Double(step))
  }
  let reducedRate = rate / Double(step)
  let last = min(s.count/2, Int(reducedRate/25))
  guard last > 3 else { return nil }
  let length = s.count-last
  var normalized = [Double](repeating: 1, count: last+1)
  var total = 0.0
  let first = max(2, Int(reducedRate/4500)-1)
  var selected: Int?
  for lag in 1...last {
   var difference = 0.0
   for i in 0..<length { let delta = s[i]-s[i+lag]; difference += delta*delta }
   total += difference
   normalized[lag] = total > 1e-12 ? difference*Double(lag)/total : 1
   let peak = lag-1
   if peak >= first && normalized[peak] < 0.22 && normalized[peak] < normalized[peak-1] && normalized[peak] <= normalized[lag] {
    selected = peak; break
   }
  }
  guard let selected else { return nil }
  let estimate = selected * step
  let lower = max(2,estimate-step), upper = min(samples.count/2-1,estimate+step)
  guard lower < upper else { return nil }
  var correlation: [Double] = []
  for lag in (lower-1)...(upper+1) {
   var cross = 0.0, left = 0.0, right = 0.0
   for i in 0..<(samples.count-lag) {
    let a = Double(samples[i]), b = Double(samples[i+lag])
    cross += a*b; left += a*a; right += b*b
   }
   correlation.append(cross / max(sqrt(left*right),1e-12))
  }
  guard let peak = (1..<(correlation.count-1)).max(by: { correlation[$0] < correlation[$1] }) else { return nil }
  let d = correlation[peak-1]-2*correlation[peak]+correlation[peak+1]
  let delta = abs(d) > 1e-12 ? 0.5*(correlation[peak-1]-correlation[peak+1])/d : 0
  let frequency = rate / (Double(lower-1+peak)+max(-1,min(1,delta)))
  return frequency >= 25 && frequency <= 4400 ? frequency : nil
 }
}
