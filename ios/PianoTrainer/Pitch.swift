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
 private let size: Int
 init(size: Int = Recognition.windowSize) { self.size = max(2048,size) }
 mutating func append(_ incoming: [Float], rate: Double) -> [Float]? {
  if rate != self.rate { samples = []; self.rate = rate }
  samples.append(contentsOf: incoming)
  if samples.count > size { samples.removeFirst(samples.count-size) }
  return samples.count == size ? samples : nil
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


// Best-effort piano polyphony. Hann-windowed FFT peaks are checked against
// calibrated key frequencies; a harmonic guard stops a single piano tone's
// upper partials from being treated as an entire chord. No audio is retained.
enum PianoChord {
 static let windowSize = 8192
 private struct Peak { let hz: Double; let amplitude: Double }
 static func detect(_ input: [Float],rate: Double,tuning: [Int:Double] = [:]) -> Set<Int> {
  guard input.count >= windowSize, rate.isFinite, rate >= 16000, Pitch.rms(input) >= Recognition.minimumRMS else { return [] }
  // Half-rate averaging retains the piano band and the full observation
  // duration while reducing FFT work in unoptimized Xcode builds.
  let step = rate >= 32000 ? 2 : 1, count = windowSize/step
  let analysisRate = rate/Double(step)
  var real = [Double](repeating:0,count:count), imag = real, windowSum = 0.0
  let source = Array(input.suffix(windowSize))
  for index in 0..<count {
   let weight = 0.5-0.5*cos(2*Double.pi*Double(index)/Double(count-1))
   var sample = 0.0
   for offset in 0..<step { sample += Double(source[index*step+offset]) }
   real[index] = sample/Double(step)*weight; windowSum += weight
  }
  var j = 0
  for i in 1..<count {
   var bit = count>>1
   while j & bit != 0 { j ^= bit; bit >>= 1 }
   j ^= bit
   if i < j { real.swapAt(i,j) }
  }
  var length = 2
  while length <= count {
   let angle = -2*Double.pi/Double(length), wr = cos(angle), wi = sin(angle)
   for start in stride(from:0,to:count,by:length) {
    var ur = 1.0, ui = 0.0
    for offset in 0..<(length/2) {
     let a = start+offset, b = a+length/2
     let vr = real[b]*ur-imag[b]*ui, vi = real[b]*ui+imag[b]*ur
     real[b] = real[a]-vr; imag[b] = imag[a]-vi
     real[a] += vr; imag[a] += vi
     let next = ur*wr-ui*wi; ui = ur*wi+ui*wr; ur = next
    }
   }
   length *= 2
  }
  let magnitudes = (0..<(count/2)).map { hypot(real[$0],imag[$0])*2/windowSum }
  let first = max(2,Int(25*Double(count)/analysisRate)), last = min(count/2-5,Int(4500*Double(count)/analysisRate))
  guard last > first else { return [] }
  let strongest = magnitudes[first...last].max() ?? 0
  let mean = magnitudes[first...last].reduce(0,+)/Double(last-first+1)
  let floor = max(Recognition.minimumRMS*0.8,max(strongest*0.035,mean*5))
  let evidenceFloor = max(Recognition.minimumRMS*0.3,max(strongest*0.008,mean*3))
  var peaks: [Peak] = []
  for bin in first...last where magnitudes[bin] >= evidenceFloor && magnitudes[bin] > magnitudes[bin-1] && magnitudes[bin] >= magnitudes[bin+1] {
   let a = log(max(1e-12,magnitudes[bin-1])), b = log(max(1e-12,magnitudes[bin])), c = log(max(1e-12,magnitudes[bin+1]))
   let divisor = a-2*b+c
   let delta = abs(divisor) > 1e-12 ? max(-0.5,min(0.5,0.5*(a-c)/divisor)) : 0
   peaks.append(Peak(hz:(Double(bin)+delta)*analysisRate/Double(count),amplitude:magnitudes[bin]))
  }
  func reference(_ midi: Int) -> Double { tuning[midi] ?? 440*pow(2,Double(midi-69)/12) }
  func close(_ a: Double,_ b: Double,_ cents: Double = Recognition.cents) -> Bool { abs(1200*log2(a/b)) < cents }
  func harmonic(_ peak: Peak,of lower: Peak) -> Bool {
   let ratio = Int((peak.hz/lower.hz).rounded())
   return (2...8).contains(ratio) && close(peak.hz,lower.hz*Double(ratio),35)
  }
  var accepted: [(Int,Peak)] = []
  for peak in peaks.sorted(by:{ $0.hz < $1.hz }) {
   guard peak.amplitude >= floor else { continue }
   guard let midi = (21...108).min(by:{ abs(log2(peak.hz/reference($0))) < abs(log2(peak.hz/reference($1))) }), close(peak.hz,reference(midi)) else { continue }
   let lower = accepted.filter { harmonic(peak,of:$0.1) }.map(\.1)
   if !lower.isEmpty {
    let independent = [2,3,5].contains { multiple in
     peaks.contains { partial in
      close(partial.hz,peak.hz*Double(multiple),35) && partial.amplitude > max(peak.amplitude*0.08,(lower.map(\.amplitude).max() ?? 0)*0.02) && !lower.contains(where:{ harmonic(partial,of:$0) }) && !peaks.contains(where:{ other in
       // A higher note's partial must not be used as evidence for a
       // phantom octave of the bass (for example C3 + E4 suggesting C4).
       other.hz > peak.hz*1.08 && other.hz < partial.hz*0.8 && other.amplitude > peak.amplitude*0.8 && harmonic(partial,of:other)
      })
     }
    }
    // Octaves share all their low harmonics. Require excess fundamental
    // energy plus a higher partial; weak/ambiguous octaves remain conservative.
    let excess = lower.allSatisfy { peak.amplitude > $0.amplitude*0.70 } && peaks.contains { close($0.hz,peak.hz*3,35) && $0.amplitude > peak.amplitude*0.06 }
    if !independent && !excess { continue }
   }
   accepted.append((midi,peak))
   if accepted.count == 8 { break }
  }
  return Set(accepted.map(\.0))
 }
}
