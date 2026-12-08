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
for chunk in 0..<3 {
 check(window.append(Array(a4[(chunk*1024)..<((chunk+1)*1024)]), rate: 48000) == nil, "Wait for complete window \(chunk)")
}
let accumulated = window.append(Array(a4[3072..<4096]), rate: 48000)
let streamed = accumulated.flatMap { Pitch.detect($0, rate: 48000) }
check(streamed != nil && abs((streamed ?? 0) - 440) < 2, "Detect A4 from 1024-frame callbacks")
check(window.append([Float](repeating: 0, count: 1024), rate: 44100) == nil, "Reset window when sample rate changes")
check(Pitch.rms([]) == 0, "Empty input level")
check(Pitch.decibels(0) == -80, "Silent meter floor")
check(abs(Pitch.decibels(0.1) + 20) < 0.001, "Meter decibel conversion")
check(Pitch.decibels(2) == 0, "Meter upper bound")
let song = PracticeSong.christmas
check(song.measures.count == 18, "Photo transcription has 18 measures including pickups")
check(song.playback.count == 84, "Playback includes opening repeat")
check(song.measures.flatMap(\.notes).count == 54, "54 written melody notes")
check(song.playback.first?.midi == 62 && song.playback.last?.midi == 67, "Starts re 4 and ends sol 4")
check(song.measures[13].notes.last?.midi == 69, "Bridge pickup is la 4 from the photo")
check(Array(song.playback.prefix(30)) == Array(song.playback.dropFirst(30).prefix(30)), "Opening repeat uses same score IDs")
for measure in song.measures {
 let beats = measure.notes.reduce(0) { $0 + $1.beats } + measure.rest
 check(beats == (measure.id == 0 || measure.id == 9 ? 1 : 3), "Beat count for bar \(measure.id)")
}
let target = SheetNote(id: 0, midi: 60, beats: 1, syllable: "test")
let repeated = SheetNote(id: 1, midi: 60, beats: 1, syllable: "test")
let nextNote = SheetNote(id: 2, midi: 62, beats: 1, syllable: "test")
var player = SongPractice(notes: [target, repeated, nextNote])
let c = 440 * pow(2, Double(60-69)/12)
let d = 440 * pow(2, Double(62-69)/12)
player.hear(c, quiet: false, tuning: [:])
check(player.status == .ready && player.position == 0, "No progression before Start")
player.start()
for _ in 0..<3 { player.hear(d, quiet: false, tuning: [:]) }
check(player.position == 0 && player.wrongMidi == 62, "Wrong note is shown and never advances")
player.hear(nil, quiet: false, tuning: [:])
check(player.position == 0 && player.wrongMidi == 62, "Unrecognized sound does not advance or erase error")
for _ in 0..<(Recognition.matchingFrames-1) { player.hear(c, quiet: false, tuning: [:]) }
check(player.position == 0, "Unstable note cannot pass")
player.hear(c, quiet: false, tuning: [:])
check(player.position == 1 && player.wrongMidi == nil, "Correct note advances immediately and clears error")
for _ in 0..<10 { player.hear(c, quiet: false, tuning: [:]) }
check(player.position == 1, "Held note cannot pass repeated target")
player.hear(nil, quiet: true, tuning: [:])
for _ in 0..<3 { player.hear(c, quiet: false, tuning: [:]) }
check(player.position == 2, "Release and replay passes repeated note")
player.pause()
for _ in 0..<3 { player.hear(d, quiet: false, tuning: [:]) }
check(player.status == .paused && player.position == 2, "Pause preserves position and ignores notes")
player.resume()
player.hear(nil, quiet: true, tuning: [:])
for _ in 0..<3 { player.hear(d, quiet: false, tuning: [:]) }
check(player.status == .finished && player.position == 3 && player.current == nil, "Last correct note finishes song")
player.start()
check(player.status == .playing && player.position == 0 && player.wrongMidi == nil, "Restart resets first note and feedback")
for _ in 0..<3 { player.hear(c * 1.02, quiet: false, tuning: [60: c * 1.02]) }
check(player.position == 1, "Song matching uses piano calibration")
var empty = SongPractice(notes: [])
empty.start()
check(empty.status == .finished, "Empty song safely finishes")
var performance = SongPractice(notes: song.playback)
performance.start()
for (position, note) in song.playback.enumerated() {
 performance.hear(nil, quiet: true, tuning: [:])
 let hz = 440 * pow(2, Double(note.midi-69)/12)
 for _ in 0..<3 { performance.hear(hz, quiet: false, tuning: [:]) }
 check(performance.position == position + 1, "Full performance note \(position+1), including repeat")
}
check(performance.status == .finished, "Complete performance reaches the final bar")
var boundary = SongPractice(notes: [target])
boundary.start()
for _ in 0..<3 { boundary.hear(c * pow(2, 50.0/1200), quiet: false, tuning: [:]) }
boundary.hear(c, quiet: false, tuning: [:])
check(boundary.position == 0, "Out-of-tune observations do not count toward stable correct pitch")
// Quiet, decaying piano-like tones with strong overtones, including sol.
for rate in [44100.0,48000.0] {
 for midi in [21,36,48,60,67,79,96,108] {
  let hz = 440 * pow(2,Double(midi-69)/12)
  let tone = (0..<4096).map { i -> Float in
   let t = Double(i)/rate
   return Float(0.012 * exp(-2*t) * (sin(2*Double.pi*hz*t) + 1.2*sin(4*Double.pi*hz*t) + 0.3*sin(6*Double.pi*hz*t)))
  }
  let detected = Pitch.detect(tone,rate:rate)
  check(detected != nil && abs(1200*log2((detected ?? 1)/hz)) < 30, "Short-window harmonic piano MIDI \(midi) at \(rate): \(String(describing:detected))")
 }
 let softSol = (0..<4096).map { Float(0.0045*sin(2*Double.pi*392*Double($0)/rate)) }
 check(abs((Pitch.detect(softSol,rate:rate) ?? 0)-392) < 2, "Soft sol below previous volume threshold")
}
var noiseState: UInt64 = 123
let noise = (0..<4096).map { _ -> Float in
 noiseState = noiseState &* 6364136223846793005 &+ 1
 return Float(Double(noiseState >> 33) / Double(UInt32.max) - 0.25) * 0.1
}
check(Pitch.detect(noise,rate:48000) == nil, "Random noise is not a note")
check(Pitch.detect([Float](repeating:0.1,count:4096),rate:48000) == nil, "DC signal is not a note")
var attack = NoteAttack()
check(attack.update(rms:0.04,duration:0.03), "First strike is an attack")
for _ in 0..<10 { check(!attack.update(rms:0.04,duration:0.03), "Held note does not retrigger") }
_ = attack.update(rms:0.006,duration:0.03)
check(attack.update(rms:0.04,duration:0.03), "Fresh strike over decay is an attack")
var retrigger = SongPractice(notes:[target,repeated,nextNote])
retrigger.start()
for _ in 0..<Recognition.matchingFrames { retrigger.hear(c,quiet:false,tuning:[:]) }
retrigger.hear(c,quiet:false,tuning:[:],attack:true)
retrigger.hear(c,quiet:false,tuning:[:])
check(retrigger.position == 2, "Repeated note accepts fresh strike without absolute silence")
for _ in 0..<Recognition.matchingFrames { retrigger.hear(d,quiet:false,tuning:[:]) }
check(retrigger.status == .finished, "Different correct note accepts legato transition")
if failures > 0 { exit(1) }
print("Passed pitch, streaming-buffer, microphone-level, score, and song progression checks")
