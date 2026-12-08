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
for _ in 0..<2 { player.hear(c, quiet: false, tuning: [:]) }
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
if failures > 0 { exit(1) }
print("Passed pitch, streaming-buffer, microphone-level, score, and song progression checks")
