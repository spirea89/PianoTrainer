import Foundation

struct SheetNote: Identifiable, Equatable, Sendable {
 let id: Int
 var midi: Int
 var beats: Double
 var syllable: String
 var restBefore: Double = 0
 var tiedFromPrevious: Bool = false
}
struct SheetMeasure: Identifiable, Sendable {
 let id: Int
 var notes: [SheetNote]
 var rest: Double
}
enum SongKey: String, CaseIterable, Sendable {
 case cMajor = "C major"
 case gMajor = "G major"
 case fMajor = "F major"
}
enum SongNoteDuration: Double, CaseIterable, Sendable {
 case sixteenth = 0.25, eighth = 0.5, dottedEighth = 0.75, quarter = 1, dottedQuarter = 1.5, half = 2, dottedHalf = 3, whole = 4
 var title: String {
  switch self {
  case .sixteenth: return "Sixteenth · ¼ beat"
  case .eighth: return "Eighth · ½ beat"
  case .dottedEighth: return "Dotted eighth · ¾ beat"
  case .quarter: return "Quarter · 1 beat"
  case .dottedQuarter: return "Dotted quarter · 1½ beats"
  case .half: return "Half · 2 beats"
  case .dottedHalf: return "Dotted half · 3 beats"
  case .whole: return "Whole · 4 beats"
  }
 }
 var dotted: Bool { self == .dottedEighth || self == .dottedQuarter || self == .dottedHalf }
 var baseBeats: Double { dotted ? rawValue/1.5 : rawValue }
 var flags: Int { baseBeats == 0.25 ? 2 : (baseBeats == 0.5 ? 1 : 0) }
}
struct PracticeSong: Sendable {
 var beatsPerBar: Int = 3
 var keySignature: SongKey = .gMajor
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

enum SongPassage {
 static func range(_ selection: ClosedRange<Int>?, count: Int) -> Range<Int> {
  guard count > 0 else { return 0..<0 }
  guard let selection else { return 0..<count }
  let first = min(count-1,max(0,selection.lowerBound))
  let last = min(count-1,max(first,selection.upperBound))
  return first..<(last+1)
 }
 static func movingStart(_ selection: ClosedRange<Int>, to boundary: Int, count: Int) -> ClosedRange<Int> {
  guard count > 0 else { return selection }
  let valid = range(selection,count:count)
  let start = min(valid.upperBound-1,max(0,boundary))
  return start...(valid.upperBound-1)
 }
 static func movingEnd(_ selection: ClosedRange<Int>, to boundary: Int, count: Int) -> ClosedRange<Int> {
  guard count > 0 else { return selection }
  let valid = range(selection,count:count)
  let end = min(count,max(valid.lowerBound+1,boundary))
  return valid.lowerBound...(end-1)
 }
}

enum PlaybackArticulation: String, CaseIterable, Sendable {
 case legato = "Legato"
 case nonLegato = "Non-legato"
}

struct MelodyEvent: Sendable {
 let position: Int?
 let start: Double
 let duration: Double
 let midi: Int?
 var tiedFromPrevious: Bool = false
}
struct MelodyPlan: Sendable {
 let events: [MelodyEvent]
 let duration: Double
 let articulation: PlaybackArticulation
 init(song: PracticeSong, selection: ClosedRange<Int>?, bpm: Double, articulation: PlaybackArticulation = .nonLegato) {
  self.articulation = articulation
  let secondsPerBeat = 60 / min(180,max(40,bpm))
  let rests = Dictionary(uniqueKeysWithValues: song.measures.filter { $0.rest > 0 }.compactMap { measure in measure.notes.last.map { ($0.id,measure.rest) } })
  var cursor = 0.0
  var result: [MelodyEvent] = []
  for index in SongPassage.range(selection,count:song.playback.count) {
   let note = song.playback[index], duration = note.beats*secondsPerBeat
   if note.restBefore > 0 {
    result.append(MelodyEvent(position:nil,start:cursor,duration:note.restBefore*secondsPerBeat,midi:nil))
    cursor += note.restBefore*secondsPerBeat
   }
   result.append(MelodyEvent(position:index,start:cursor,duration:duration,midi:note.midi,tiedFromPrevious:note.tiedFromPrevious))
   cursor += duration
   if let beats = rests[note.id] {
    result.append(MelodyEvent(position:nil,start:cursor,duration:beats*secondsPerBeat,midi:nil))
    cursor += beats*secondsPerBeat
   }
  }
  events = result; duration = cursor
 }
 func position(at time: Double) -> Int? {
  guard time >= 0 && time < duration else { return nil }
  return events.first { time >= $0.start && time < $0.start+$0.duration }?.position
 }
 // The keyboard follows sounding note lengths, including legato overlap,
 // rather than the staff cursor that intentionally stays put during rests.
 func pressedKeys(at time: Double) -> Set<Int> {
  guard time >= 0 && time < duration else { return [] }
  return Set(events.enumerated().compactMap { index,event in
   guard let midi = event.midi, time >= event.start,
         time < event.start+soundingDuration(at:index) else { return nil }
   return midi
  })
 }
 private func isTie(_ index: Int) -> Bool {
  guard index > 0 && events.indices.contains(index) else { return false }
  let note = events[index], previous = events[index-1]
  return note.tiedFromPrevious && note.midi != nil && previous.midi == note.midi && abs(previous.start+previous.duration-note.start) < 0.00001
 }
 func isTiedContinuation(at position: Int) -> Bool {
  guard let index = events.firstIndex(where:{ $0.position == position }) else { return false }
  return isTie(index)
 }
 func soundingDuration(at index: Int) -> Double {
  guard events.indices.contains(index), events[index].midi != nil, !isTie(index) else { return 0 }
  var end = index, duration = events[index].duration
  while end+1 < events.count && isTie(end+1) { end += 1; duration += events[end].duration }
  // Ties sustain fully in both styles. Articulation affects separate notes.
  guard articulation == .legato else { return end > index ? duration : duration*0.9 }
  let hasNextNote = end+1 < events.count && events[end+1].midi != nil
  return duration + (hasNextNote ? min(0.03,events[end+1].duration*0.1) : 0)
 }
 // A small piano-like additive synthesizer. Output is generated in memory;
 // no recordings, downloaded samples, or saved audio files are used.
 func samples(rate: Double) -> [Float] {
  guard rate > 0 else { return [] }
  var output = [Float](repeating:0,count:Int(ceil(duration*rate)))
  for (index,event) in events.enumerated() {
   if Task.isCancelled { return [] }
   guard let midi = event.midi else { continue }
   let first = Int((event.start*rate).rounded())
   let sounding = soundingDuration(at:index)
   let count = min(output.count-first,Int(ceil(sounding*rate)))
   let frequency = 440*pow(2,Double(midi-69)/12)
   for frame in 0..<max(0,count) {
    if frame % 1024 == 0 && Task.isCancelled { return [] }
    let t = Double(frame)/rate
    guard t < sounding else { continue }
    let phase = 2*Double.pi*frequency*t
    let envelope = min(1,t/0.006)*exp(-2.1*t)*min(1,(sounding-t)/0.025)
    let tone = sin(phase)+0.35*sin(2*phase)+0.14*sin(3*phase)+0.06*sin(4*phase)
    output[first+frame] += Float(0.19*envelope*tone)
   }
  }
  if !output.isEmpty { output[output.count-1] = 0 }
  return output
 }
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
 private var repeats = false
 private var lastAcceptedMidi: Int?
 private(set) var range: Range<Int>
 private(set) var completedLoops = 0
 let notes: [SheetNote]
 init(notes: [SheetNote], selection: ClosedRange<Int>? = nil) {
  self.notes = notes; range = SongPassage.range(selection,count:notes.count); position = range.lowerBound
 }
 var current: SheetNote? { range.contains(position) ? notes[position] : nil }
 var notesCompleted: Int { min(range.count,max(0,position-range.lowerBound)) }
 mutating func start(selection: ClosedRange<Int>? = nil, repeatPassage: Bool = false) {
  range = SongPassage.range(selection,count:notes.count); repeats = repeatPassage; completedLoops = 0
  position = range.lowerBound; wrongMidi = nil; candidate = nil; stable = 0
  waitingForRelease = false; lastAcceptedMidi = nil; status = range.isEmpty ? .finished : .playing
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
   let previous = lastAcceptedMidi ?? expected.midi
   if attack || (correct && previous != expected.midi) { waitingForRelease = false }
   else { return false }
  }
  let heard = correct ? expected.midi : (21...108).min { abs(log2(hz / reference($0))) < abs(log2(hz / reference($1))) }!
  if candidate == heard && candidateMatches == correct { stable += 1 }
  else { candidate = heard; candidateMatches = correct; stable = 1 }
  guard stable >= Recognition.matchingFrames else { return false }
  if !correct { wrongMidi = heard; return false }
  lastAcceptedMidi = expected.midi
  position += 1
  while position < range.upperBound && notes[position].tiedFromPrevious && notes[position].midi == expected.midi && notes[position].restBefore == 0 { position += 1 }
  wrongMidi = nil; candidate = nil; stable = 0; waitingForRelease = true
  if position == range.upperBound {
   completedLoops += 1
   if repeats { position = range.lowerBound }
   else { status = .finished }
  }
  return true
 }
}

// Keyboard geometry uses white-key units so black keys sit between the
// correct white keys, with no black key between mi/fa or si/do.
struct SongKeyboardLayout {
 let whiteKeys: [Int]
 let blackKeys: [Int]
 init(notes: [SheetNote], extraMIDIs: [Int] = []) {
  let pitches = notes.map(\.midi)+extraMIDIs
  let lowest = min(108,max(21,pitches.min() ?? 60))
  let highest = min(108,max(lowest,pitches.max() ?? 72))
  let lower = max(21,(lowest/12)*12)
  var upper = min(108,highest+2)
  while Self.isBlack(upper) && upper < 108 { upper += 1 }
  whiteKeys = (lower...upper).filter { !Self.isBlack($0) }
  blackKeys = (lower...upper).filter(Self.isBlack)
 }
 static func isBlack(_ midi: Int) -> Bool { [1,3,6,8,10].contains(midi % 12) }
 func center(of midi: Int) -> Double? {
  if let index = whiteKeys.firstIndex(of:midi) { return Double(index)+0.5 }
  guard blackKeys.contains(midi) else { return nil }
  return Double(whiteKeys.filter { $0 < midi }.count)
 }
}

// Only natural demo completion can hand control to the microphone.
struct SongLesson {
 enum Phase: Equatable { case idle, demonstration, waitingForInput, yourTurn, paused }
 private(set) var phase: Phase = .idle
 private(set) var completedRounds = 0
 private var resumeInput = false
 mutating func start() { completedRounds = 0; phase = .demonstration; resumeInput = false }
 @discardableResult mutating func demonstrationFinished() -> Bool {
  guard phase == .demonstration else { return false }
  phase = .waitingForInput; return true
 }
 mutating func microphoneStarted() { if phase == .waitingForInput { phase = .yourTurn } }
 @discardableResult mutating func partCompleted() -> Bool {
  guard phase == .yourTurn else { return false }
  completedRounds += 1; phase = .demonstration; return true
 }
 mutating func pause() {
  guard phase != .idle && phase != .paused else { return }
  resumeInput = phase == .yourTurn || phase == .waitingForInput; phase = .paused
 }
 mutating func resume() { if phase == .paused { phase = resumeInput ? .waitingForInput : .demonstration } }
}

struct RecognizedPianoNote: Equatable {
 let midi: Int
 let correct: Bool
 static func resolve(_ hz: Double?, quiet: Bool, expected: Int, tuning: [Int:Double]) -> Self? {
  guard !quiet, let hz, hz.isFinite, hz > 0 else { return nil }
  func reference(_ midi: Int) -> Double { tuning[midi] ?? 440*pow(2,Double(midi-69)/12) }
  if abs(1200*log2(hz/reference(expected))) < Recognition.cents { return Self(midi:expected,correct:true) }
  let nearest = (21...108).min { abs(log2(hz/reference($0))) < abs(log2(hz/reference($1))) }!
  return Self(midi:nearest,correct:false)
 }
}
struct PracticeKeyFeedback {
 private(set) var note: RecognizedPianoNote?
 private(set) var strikeSerial = 0
 private var target: Int?
 private var latched: RecognizedPianoNote?
 mutating func clear() { note = nil; target = nil; latched = nil }
 mutating func observe(_ hz: Double?, quiet: Bool, expected: Int, tuning: [Int:Double], attack: Bool) {
  guard let next = RecognizedPianoNote.resolve(hz,quiet:quiet,expected:expected,tuning:tuning) else {
   if quiet { clear() } else { note = nil }; return
  }
  if latched?.midi != next.midi || attack {
   strikeSerial += 1; target = expected; note = next; latched = next
  } else if target == expected { note = next; latched = next }
  else { note = latched }
  // Retain a correct held key's color when the staff advances. It belongs
  // to the note just answered, until release, a new pitch, or a fresh strike.
 }
}

// A value draft keeps edits transactional: Cancel never changes the source.
// Playback order is a list of measure occurrences, so editing a written
// Christmas note also changes its repeated occurrence automatically.
struct SongDraft: Identifiable {
 let id = UUID()
 var title: String
 var beatsPerBar: Int
 var keySignature: SongKey
 var reviewNotes: [String] = []
 private(set) var measures: [SheetMeasure]
 private var order: [Int]
 private var nextNoteID: Int
 init(song: PracticeSong) {
  title = song.title; beatsPerBar = song.beatsPerBar; keySignature = song.keySignature
  measures = song.measures; nextNoteID = (song.measures.flatMap(\.notes).map(\.id).max() ?? -1)+1
  let owners = Dictionary(uniqueKeysWithValues: song.measures.flatMap { bar in bar.notes.map { ($0.id,bar.id) } })
  var sequence: [Int] = []
  var previous: SheetNote?
  for note in song.playback {
   guard let barID = owners[note.id], let bar = song.measures.first(where: { $0.id == barID }) else { continue }
   if sequence.last != barID || (note.id == bar.notes.first?.id && previous?.id == bar.notes.last?.id) { sequence.append(barID) }
   previous = note
  }
  order = sequence.isEmpty ? song.measures.map(\.id) : sequence
 }
 init() {
  title = "New song"; beatsPerBar = 3; keySignature = .cMajor
  measures = [SheetMeasure(id:0,notes:[SheetNote(id:0,midi:60,beats:1,syllable:"")],rest:0)]
  order = [0]; nextNoteID = 1
 }
 var notes: [SheetNote] { measures.flatMap(\.notes) }
 var playbackMeasureOrder: [Int] {
  let indices = Dictionary(uniqueKeysWithValues:measures.enumerated().map { ($0.element.id,$0.offset) })
  return order.compactMap { indices[$0] }
 }
 func note(_ id: Int?) -> SheetNote? { notes.first { $0.id == id } }
 func bar(for id: Int?) -> SheetMeasure? { measures.first { $0.notes.contains { $0.id == id } } }
 mutating func update(_ id: Int, midi: Int? = nil, beats: Double? = nil, syllable: String? = nil, restBefore: Double? = nil, tiedFromPrevious: Bool? = nil) {
  guard let b = measures.firstIndex(where: { $0.notes.contains { $0.id == id } }), let n = measures[b].notes.firstIndex(where: { $0.id == id }) else { return }
  if let midi { measures[b].notes[n].midi = min(108,max(21,midi)) }
  if let beats, SongNoteDuration(rawValue:beats) != nil { measures[b].notes[n].beats = beats }
  if let syllable { measures[b].notes[n].syllable = syllable }
  if let restBefore, restBefore == 0 || SongNoteDuration(rawValue:restBefore) != nil { measures[b].notes[n].restBefore = restBefore }
  if let tiedFromPrevious { measures[b].notes[n].tiedFromPrevious = tiedFromPrevious }
  normalizeTies()
 }
 @discardableResult mutating func insert(relativeTo id: Int?, before: Bool, midi: Int, beats: Double) -> Int {
  let note = SheetNote(id:nextNoteID,midi:min(108,max(21,midi)),beats:SongNoteDuration(rawValue:beats)?.rawValue ?? 1,syllable:"")
  nextNoteID += 1
  if let b = measures.firstIndex(where: { $0.notes.contains { $0.id == id } }), let n = measures[b].notes.firstIndex(where: { $0.id == id }) {
   measures[b].notes.insert(note,at:n+(before ? 0 : 1))
  } else {
   if measures.isEmpty { measures = [SheetMeasure(id:0,notes:[],rest:0)]; order = [0] }
   measures[measures.count-1].notes.append(note)
  }
  normalizeTies(); return note.id
 }
 @discardableResult mutating func delete(_ id: Int) -> Int? {
  let original = notes
  guard let index = original.firstIndex(where: { $0.id == id }), let b = measures.firstIndex(where: { $0.notes.contains { $0.id == id } }) else { return nil }
  measures[b].notes.removeAll { $0.id == id }
  if measures[b].notes.isEmpty {
   let barID = measures[b].id; measures.remove(at:b); order.removeAll { $0 == barID }
  }
  normalizeTies()
  let remaining = notes
  return remaining.isEmpty ? nil : remaining[min(index,remaining.count-1)].id
 }
 @discardableResult mutating func addBar(midi: Int = 60) -> Int {
  let barID = (measures.map(\.id).max() ?? -1)+1
  let note = SheetNote(id:nextNoteID,midi:min(108,max(21,midi)),beats:1,syllable:"")
  nextNoteID += 1; measures.append(SheetMeasure(id:barID,notes:[note],rest:0)); order.append(barID)
  return note.id
 }
 func canTie(_ id: Int?) -> Bool {
  let all = notes
  guard let index = all.firstIndex(where: { $0.id == id }), index > 0 else { return false }
  let note = all[index], previous = all[index-1]
  guard note.midi == previous.midi && note.restBefore == 0 else { return false }
  if let bar = bar(for:previous.id), bar.notes.last?.id == previous.id && bar.rest > 0 { return false }
  return true
 }
 private mutating func normalizeTies() {
  for b in measures.indices {
   for n in measures[b].notes.indices {
    if measures[b].notes[n].tiedFromPrevious && !canTie(measures[b].notes[n].id) { measures[b].notes[n].tiedFromPrevious = false }
   }
  }
 }
 func song() -> PracticeSong {
  let bars = Dictionary(uniqueKeysWithValues:measures.map { ($0.id,$0) })
  let cleanTitle = title.trimmingCharacters(in:.whitespacesAndNewlines)
  return PracticeSong(beatsPerBar:beatsPerBar,keySignature:keySignature,title:cleanTitle.isEmpty ? "Untitled song" : cleanTitle,measures:measures,
                      playback:order.flatMap { bars[$0]?.notes ?? [] })
 }
}

// Accidentals apply to the rest of a bar, so an edited natural after a sharp
// (or F-sharp after F-natural in G major) needs an explicit cancellation.
enum SongNotation {
 static func naturalPitch(_ midi: Int,key: SongKey) -> Int {
  if key == .fMajor && midi % 12 == 10 { return midi+1 }
  return midi-(SongKeyboardLayout.isBlack(midi) ? 1 : 0)
 }
 static func defaultAccidental(_ natural: Int,key: SongKey) -> Int {
  if key == .gMajor && natural % 12 == 5 { return 1 }
  if key == .fMajor && natural % 12 == 11 { return -1 }
  return 0
 }
 static func symbol(_ value: Int) -> String { value > 0 ? "♯" : (value < 0 ? "♭" : "♮") }
 static func accidentalChanges(measures: [SheetMeasure],key: SongKey) -> [Int:String] {
  var symbols: [Int:String] = [:]
  for bar in measures {
   var state: [Int:Int] = [:]
   for note in bar.notes {
    let natural = naturalPitch(note.midi,key:key), accidental = note.midi-natural
    let prior = state[natural] ?? defaultAccidental(natural,key:key)
    if accidental != prior { symbols[note.id] = symbol(accidental) }
    state[natural] = accidental
   }
  }
  return symbols
 }
}
