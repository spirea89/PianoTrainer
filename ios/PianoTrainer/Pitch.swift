import Foundation

enum Pitch {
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
  }
  for lag in (first+1)..<last where c[lag] > 0.88 && c[lag] > c[lag-1] && c[lag] >= c[lag+1] {
   let d = c[lag-1] - 2*c[lag] + c[lag+1]
   let delta = abs(d) > 1e-12 ? 0.5*(c[lag-1]-c[lag+1])/d : 0
   return rate / (Double(lag)+delta)
  }
  return nil
 }
}

