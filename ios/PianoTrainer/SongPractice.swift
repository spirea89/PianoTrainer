import Foundation

struct SheetNote: Identifiable, Equatable {
 let id: Int
 let midi: Int
 let beats: Double
 let syllable: String
}
struct SheetMeasure: Identifiable {
 let id: Int
 let notes: [SheetNote]
 let rest: Double
}
struct PracticeSong {
 let title: String
 let measures: [SheetMeasure]
 // Written note IDs identify the transcription; playback unfolds repeats.
 // The scrolling staff uses playback indices to distinguish occurrences.
 let playback: [SheetNote]
 static let christmas: PracticeSong = {
  var nextID = 0
  func bar(_ id: Int, _ entries: [(Int, Double, String)], rest: Double = 0) -> SheetMeasure {
   let notes = entries.map { midi, beats, text in
    defer { nextID += 1 }
    return SheetNote(id: nextID, midi: midi, beats: beats, syllable: text)
   }
   return SheetMeasure(id: id, notes: notes, rest: rest)
  }
  // Right-hand melody manually transcribed from the supplied photo.
  // One sharp in the key signature means every written F is F-sharp.
  let opening = [
   bar(0, [(62,1,"We")]),
   bar(1, [(67,1,"wish"),(67,0.5,"you"),(69,0.5,"a"),(67,0.5,"mer"),(66,0.5,"ry")]),
   bar(2, [(64,1,"Christ"),(64,1,"mas"),(64,1,"we")]),
   bar(3, [(69,1,"wish"),(69,0.5,"you"),(71,0.5,"a"),(69,0.5,"mer"),(67,0.5,"ry")]),
   bar(4, [(66,1,"Christ"),(62,1,"mas"),(62,1,"we")]),
   bar(5, [(71,1,"wish"),(71,0.5,"you"),(72,0.5,"a"),(71,0.5,"mer"),(69,0.5,"ry")]),
   bar(6, [(67,1,"Christ"),(64,1,"mas"),(62,0.5,"and"),(62,0.5,"a")]),
   bar(7, [(64,1,"hap"),(69,1,"py"),(66,1,"New")]),
   bar(8, [(67,2,"Year")], rest: 1)
  ]
  let ending = [
   bar(9, [(62,1,"Good")]),
   bar(10, [(67,1,"tid"),(67,1,"ings"),(67,1,"we")]),
   bar(11, [(66,2,"bring"),(66,1,"for")]),
   bar(12, [(67,1,"you"),(66,1,"and"),(64,1,"your")]),
   bar(13, [(62,2,"kin"),(69,1,"We")]),
   bar(14, [(71,1,"wish"),(69,0.5,"you"),(69,0.5,"a"),(67,0.5,"mer"),(67,0.5,"ry")]),
   bar(15, [(74,1,"Christ"),(62,1,"mas"),(62,0.5,"and"),(62,0.5,"a")]),
   bar(16, [(64,1,"hap"),(69,1,"py"),(66,1,"New")]),
   bar(17, [(67,2,"Year")], rest: 1)
  ]
  let first = opening.flatMap(\.notes)
  return PracticeSong(title: "We Wish You a Merry Christmas", measures: opening + ending,
                      playback: first + first + ending.flatMap(\.notes))
 }()
}

struct SongPractice {
 enum Status: Equatable { case ready, playing, paused, finished }
 private(set) var status: Status = .ready
 private(set) var position = 0
 private(set) var wrongMidi: Int?
 private(set) var waitingForRelease = false
 private var candidate: Int?
 private var candidateMatches = false
 private var stable = 0
 let notes: [SheetNote]
 var current: SheetNote? { notes.indices.contains(position) ? notes[position] : nil }
 mutating func start() {
  position = 0; wrongMidi = nil; candidate = nil; stable = 0
  waitingForRelease = false; status = notes.isEmpty ? .finished : .playing
 }
 mutating func pause() {
  guard status == .playing else { return }
  status = .paused; stable = 0; candidate = nil; waitingForRelease = true
 }
 mutating func resume() { if status == .paused { status = .playing } }
 // Returns true only when the expected note was accepted, never on a wrong
 // note or silence. Repeated notes need release or a fresh attack; a different
 // matching note can follow directly without waiting for acoustic silence.
 @discardableResult mutating func hear(_ hz: Double?, quiet: Bool, tuning: [Int: Double], attack: Bool = false) -> Bool {
  guard status == .playing, let expected = current else { return false }
  if quiet { waitingForRelease = false; stable = 0; candidate = nil; return false }
  guard let hz, hz.isFinite, hz > 0 else { stable = 0; candidate = nil; return false }
  func reference(_ midi: Int) -> Double { tuning[midi] ?? 440 * pow(2, Double(midi - 69) / 12) }
  let correct = abs(1200 * log2(hz / reference(expected.midi))) < Recognition.cents
  if waitingForRelease {
   let previous = position > 0 ? notes[position-1].midi : expected.midi
   if attack || (correct && previous != expected.midi) { waitingForRelease = false }
   else { return false }
  }
  let heard = correct ? expected.midi : (21...108).min { abs(log2(hz / reference($0))) < abs(log2(hz / reference($1))) }!
  if candidate == heard && candidateMatches == correct { stable += 1 }
  else { candidate = heard; candidateMatches = correct; stable = 1 }
  guard stable >= Recognition.matchingFrames else { return false }
  if !correct { wrongMidi = heard; return false }
  position += 1; wrongMidi = nil; candidate = nil; stable = 0; waitingForRelease = true
  if position == notes.count { status = .finished }
  return true
 }
}
