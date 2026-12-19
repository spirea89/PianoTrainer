import Foundation

enum SongHand: String, CaseIterable, Codable, Sendable {
 case left, right
 var title: String { self == .left ? "Left hand" : "Right hand" }
 var short: String { self == .left ? "L" : "R" }
}
enum SongHands: String, CaseIterable {
 case both = "Both hands", left = "Left only", right = "Right only"
 func includes(_ hand: SongHand) -> Bool { self == .both || (self == .left && hand == .left) || (self == .right && hand == .right) }
}
struct HandPitch: Equatable, Codable, Sendable {
 var midi: Int
 var hand: SongHand
 var tiedFromPrevious: Bool = false
}
struct SheetNote: Identifiable, Equatable, Codable, Sendable {
 let id: Int
 var midi: Int
 var beats: Double
 var syllable: String
 var restBefore: Double = 0
 var tiedFromPrevious: Bool = false
 var hand: SongHand = .right
 // A step contains simultaneous pitches of one shared written duration.
 var chord: [HandPitch] = []
 var tones: [HandPitch] { [HandPitch(midi:midi,hand:hand,tiedFromPrevious:tiedFromPrevious)]+chord }
}

struct SheetMeasure: Identifiable, Codable, Sendable {
 let id: Int
 var notes: [SheetNote]
 var rest: Double
}
enum SongKey: String, CaseIterable, Codable, Sendable {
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
enum SongClef: String, Codable, CaseIterable {
 case treble, bass
 var title: String { self == .treble ? "Treble clef" : "Bass clef" }
 // E4 is the treble bottom line; G2 is the bass bottom line.
 func stepsAboveBottom(_ midi: Int,key: SongKey) -> Int {
  let pitch = SongNotation.naturalPitch(midi,key:key)
  let steps = [0,0,1,1,2,3,3,4,4,5,5,6]
  return (pitch/12-1)*7+steps[pitch%12]-(self == .bass ? 18 : 30)
 }
}
enum SongStaffLayout: String, Codable, CaseIterable {
 case treble, grand
 var title: String { self == .grand ? "Two staves · both hands" : "One staff · right hand" }
}
struct PracticeSong: Codable, Sendable {
 var beatsPerBar: Int = 3
 var keySignature: SongKey = .gMajor
 var staffLayout: SongStaffLayout? = nil
 var leftHandClef: SongClef? = nil
 var effectiveLeftClef: SongClef { leftHandClef ?? .bass }
 var usesGrandStaff: Bool { staffLayout == .grand || measures.flatMap(\.notes).flatMap(\.tones).contains { $0.hand == .left } }
 let title: String
 let measures: [SheetMeasure]
 // Written note IDs identify the transcription; playback unfolds repeats.
 // The scrolling staff uses playback indices to distinguish occurrences.
 let playback: [SheetNote]
 static let christmasMelodyLegacy: PracticeSong = {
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
 // The photographed score is a grand staff, not a melody-only arrangement.
 // Each bass pitch is split over the shared onset grid with individual ties;
 // notation merges these segments back into the printed half/dotted-half note.
 static let christmas: PracticeSong = {
  let bass: [Int:[(Int,Double)]] = [
   1:[(43,3)], 2:[(48,3)], 3:[(45,3)], 4:[(50,3)],
   5:[(47,3)], 6:[(52,2),(47,1)], 7:[(48,2),(50,1)], 8:[(43,2)],
   10:[(43,2),(47,1)], 11:[(50,2)], 12:[(45,2),(49,1)], 13:[(50,2)],
   14:[(43,3)], 15:[(47,3)], 16:[(48,2),(50,1)], 17:[(43,2)]
  ]
  let bars = christmasMelodyLegacy.measures.map { source -> SheetMeasure in
   var bar = source
   // The colon after the first Year is a repeat sign, not a quarter rest.
   // Both two-beat endings complement their preceding one-beat pickups.
   if bar.id == 8 || bar.id == 17 { bar.rest = 0 }
   var beat = 0.0, previousBass: Int?
   for index in bar.notes.indices {
    var start = 0.0
    var pitch: Int?
    for (midi,duration) in bass[bar.id] ?? [] {
     if beat >= start && beat < start+duration { pitch = midi; break }
     start += duration
    }
    if let pitch { bar.notes[index].chord = [HandPitch(midi:pitch,hand:.left,tiedFromPrevious:previousBass == pitch)] }
    previousBass = pitch; beat += bar.notes[index].beats
   }
   return bar
  }
  let order = Array(0...8)+Array(0...8)+Array(9...17)
  return PracticeSong(beatsPerBar:3,keySignature:.gMajor,staffLayout:.grand,leftHandClef:.bass,title:christmasMelodyLegacy.title,measures:bars,playback:order.flatMap { bars[$0].notes })
 }()
 // Upgrade only the untouched built-in melody from the previous app. Any
 // edited or renamed version remains intact.
 var upgradingLegacyChristmas: PracticeSong {
  let old = Self.christmasMelodyLegacy
  let matches = title == old.title && beatsPerBar == old.beatsPerBar && keySignature == old.keySignature && staffLayout == nil && leftHandClef == nil && playback == old.playback && measures.count == old.measures.count && zip(measures,old.measures).allSatisfy { $0.id == $1.id && $0.rest == $1.rest && $0.notes == $1.notes }
  return matches ? Self.christmas : self
 }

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
 var hand: SongHand = .right
}
struct MelodyPlan: Sendable {
 let events: [MelodyEvent]
 let duration: Double
 let articulation: PlaybackArticulation
 private let soundingLengths: [Double]
 private let tiedEvents: Set<Int>
 init(song: PracticeSong, selection: ClosedRange<Int>?, bpm: Double, articulation: PlaybackArticulation = .nonLegato, hands: SongHands = .both) {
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
   let tones = note.tones.filter { hands.includes($0.hand) }
   if tones.isEmpty { result.append(MelodyEvent(position:index,start:cursor,duration:duration,midi:nil)) }
   for tone in tones {
    result.append(MelodyEvent(position:index,start:cursor,duration:duration,midi:tone.midi,tiedFromPrevious:tone.tiedFromPrevious,hand:tone.hand))
   }
   cursor += duration
   if let beats = rests[note.id] {
    result.append(MelodyEvent(position:nil,start:cursor,duration:beats*secondsPerBeat,midi:nil))
    cursor += beats*secondsPerBeat
   }
  }
  events = result; duration = cursor
  var roots = Array(result.indices), previousByVoice: [Int:Int] = [:], continuations = Set<Int>()
  var lengths = result.map { $0.midi == nil ? 0 : $0.duration }, lastByRoot: [Int:Int] = [:]
  for index in result.indices {
   let event = result[index]
   guard let midi = event.midi else { continue }
   let voice = midi+(event.hand == .left ? 0 : 128)
   if event.tiedFromPrevious, let previous = previousByVoice[voice], abs(result[previous].start+result[previous].duration-event.start) < 0.00001 {
    let root = roots[previous]; roots[index] = root; lengths[root] += event.duration; lengths[index] = 0
    continuations.insert(index)
   }
   previousByVoice[voice] = index; lastByRoot[roots[index]] = index
  }
  for (root,last) in lastByRoot {
   if articulation == .nonLegato {
    if root == last { lengths[root] *= 0.9 }
   } else if let next = result.dropFirst(last+1).first(where:{ $0.midi != nil && $0.hand == result[root].hand && abs($0.start-result[last].start-result[last].duration) < 0.00001 }) {
    lengths[root] += min(0.03,next.duration*0.1)
   }
  }
  soundingLengths = lengths; tiedEvents = continuations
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
 func isTiedContinuation(at position: Int) -> Bool {
  let indices = events.indices.filter { events[$0].position == position && events[$0].midi != nil }
  return !indices.isEmpty && indices.allSatisfy { tiedEvents.contains($0) }
 }
 func soundingDuration(at index: Int) -> Double { soundingLengths.indices.contains(index) ? soundingLengths[index] : 0 }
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
  // Prevent large chords from clipping the output.
  let peak = output.reduce(Float(0)) { max($0,abs($1)) }
  if peak > 0.9 { let gain = 0.9/peak; for index in output.indices { output[index] *= gain } }
  if !output.isEmpty { output[output.count-1] = 0 }
  return output
 }
}

// Context gate for song mistakes, separate from the detector's cents tolerance.
// Distant pitches are ignored, never treated as a correct answer or a rest.
enum SongMistakePolicy {
 static let semitoneRadius = 2
 static func isNearby(_ heard: Int,to expected: Int) -> Bool { abs(heard-expected) <= semitoneRadius }
 static func relevant(_ heard: Set<Int>,expected: Set<Int>) -> Set<Int> {
  heard.filter { pitch in expected.contains { isNearby(pitch,to:$0) } }
 }
}
struct SongPitchAttempt: Equatable, Sendable {
 let expected: Int
 let heard: Int
 var correct: Bool { expected == heard }
}
typealias SongAttemptResults = [Int:[Int:SongPitchAttempt]]
enum SongAttemptReview {
 static func grade(_ results: SongAttemptResults,steps: ClosedRange<Int>,midi: Int) -> Bool? {
  let attempts = steps.compactMap { results[$0]?[midi] }
  return attempts.isEmpty ? nil : attempts.allSatisfy(\.correct)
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
 private var advanceOnAttempt = false
 private(set) var results: SongAttemptResults = [:]
 private var ringingPitches: Set<Int> = []
 private var lastAcceptedMidi: Int?
 private var chordStable: [Int:Int] = [:]
 private var blockedPitches: Set<Int> = []
 private var absentFrames: [Int:Int] = [:]
 private(set) var range: Range<Int>
 private(set) var completedLoops = 0
 let notes: [SheetNote]
 let hands: SongHands
 private(set) var acceptedPitches: Set<Int> = []
 var remainingTones: [HandPitch] { requiredTones(at:position).filter { !acceptedPitches.contains($0.midi) } }
 private func requiredTones(at index: Int) -> [HandPitch] {
  guard range.contains(index) else { return [] }
  return notes[index].tones.filter { tone in
   guard hands.includes(tone.hand) else { return false }
   if index > range.lowerBound && notes[index].restBefore == 0 && tone.tiedFromPrevious && notes[index-1].tones.contains(where:{ $0.midi == tone.midi && $0.hand == tone.hand }) { return false }
   return true
  }
 }
 var stepGrades: [Int:Bool] {
  var grades: [Int:Bool] = [:]
  for (index,answers) in results where answers.count == requiredTones(at:index).count && !answers.isEmpty { grades[index] = answers.values.allSatisfy(\.correct) }
  return grades
 }
 var answeredCount: Int { results.values.reduce(0) { $0+$1.count } }
 var correctCount: Int { results.values.reduce(0) { $0+$1.values.filter(\.correct).count } }
 var expectedCount: Int { range.reduce(0) { $0+requiredTones(at:$1).count } }
 var allGreen: Bool { expectedCount > 0 && answeredCount == expectedCount && correctCount == expectedCount }
 private var stepHeard: Set<Int> { Set(results[position]?.values.map(\.heard) ?? []) }
 var feedbackTargets: Set<Int> { Set(current?.tones.filter { hands.includes($0.hand) }.map(\.midi) ?? []) }
 func relevantPitches(_ pitches: Set<Int>) -> Set<Int> { SongMistakePolicy.relevant(pitches,expected:feedbackTargets) }
 var expectedMidi: Int? { remainingTones.first?.midi }
 init(notes: [SheetNote], selection: ClosedRange<Int>? = nil, hands: SongHands = .both) {
  self.notes = notes; self.hands = hands; range = SongPassage.range(selection,count:notes.count); position = range.lowerBound
 }
 var current: SheetNote? { range.contains(position) ? notes[position] : nil }
 var notesCompleted: Int { min(range.count,max(0,position-range.lowerBound)) }
 mutating func start(selection: ClosedRange<Int>? = nil, repeatPassage: Bool = false,advanceOnAttempt: Bool = false) {
  self.advanceOnAttempt = advanceOnAttempt; results = [:]; ringingPitches = []
  range = SongPassage.range(selection,count:notes.count); repeats = repeatPassage; completedLoops = 0
  position = range.lowerBound; wrongMidi = nil; candidate = nil; stable = 0
  waitingForRelease = false; lastAcceptedMidi = nil; acceptedPitches = []; status = range.isEmpty ? .finished : .playing
  chordStable = [:]; blockedPitches = []; absentFrames = [:]
  skipInactive()
 }
 // A tapped note becomes the new start, while the selected end is preserved.
 @discardableResult mutating func restartFollowing(at index: Int, selection: ClosedRange<Int>? = nil) -> Bool {
  let passage = SongPassage.range(selection,count:notes.count)
  guard passage.contains(index) else { return false }
  start(selection:index...(passage.upperBound-1),repeatPassage:true)
  return true
 }
 // Following consumes one written step without recording correct/incorrect answers.
 @discardableResult mutating func followStrike() -> Bool {
  guard status == .playing else { return false }
  acceptedPitches.formUnion(remainingTones.map(\.midi))
  return finishAnswer()
 }
 mutating func pause() {
  guard status == .playing else { return }
  if let candidate { blockedPitches.insert(candidate) }
  blockedPitches.formUnion(chordStable.filter { $0.value > 0 }.map(\.key))
  status = .paused; stable = 0; candidate = nil; waitingForRelease = true
  chordStable = [:]; blockedPitches.formUnion(remainingTones.map(\.midi))
 }
 mutating func resume() { if status == .paused { status = .playing } }
 // Attempt grading records nearby wrong notes and moves on in either song mode.
 // Silence, unrelated pitches, and held keys are never fresh answers.
 @discardableResult mutating func hear(_ hz: Double?, quiet: Bool, tuning: [Int: Double], attack: Bool = false) -> Bool {
  guard status == .playing, let expected = current else { return false }
  if quiet { clearEvidence(); return false }
  guard let hz, hz.isFinite, hz > 0 else { stable = 0; candidate = nil; return false }
  func reference(_ midi: Int) -> Double { tuning[midi] ?? 440 * pow(2, Double(midi - 69) / 12) }
  let target = remainingTones.min { abs(log2(hz/reference($0.midi))) < abs(log2(hz/reference($1.midi))) }?.midi ?? expected.midi
  let correct = abs(1200*log2(hz/reference(target))) < Recognition.cents
  let heard = correct ? target : (21...108).min { abs(log2(hz/reference($0))) < abs(log2(hz/reference($1))) }!
  guard correct || SongMistakePolicy.isNearby(heard,to:target) else { stable = 0; candidate = nil; chordStable = [:]; return false }
  observeRelease([heard])
  if advanceOnAttempt && (stepHeard.contains(heard) || (!correct && ringingPitches.contains(heard) && !attack)) { stable = 0; candidate = nil; return false }
  if waitingForRelease {
   if blockedPitches.contains(heard) && !attack { return false }
   let previous = lastAcceptedMidi ?? expected.midi
   if attack || (correct && previous != target) || (advanceOnAttempt && previous != heard) { waitingForRelease = false }
   else { return false }
  }
  if candidate == heard && candidateMatches == correct { stable += 1 }
  else { candidate = heard; candidateMatches = correct; stable = 1 }
  guard stable >= Recognition.matchingFrames else { return false }
  if !correct && !advanceOnAttempt { wrongMidi = heard; return false }
  storeAnswer(expected:target,heard:heard)
  return finishAnswer()
 }
 // Correct keys are assigned first. In review mode, other new stable pitches
 // answer the nearest remaining chord slots, so a wrong hand does not stall.
 @discardableResult mutating func hearPitches(_ pitches: Set<Int>,quiet: Bool,attack: Bool = false) -> Bool {
  guard status == .playing, let current else { return false }
  if quiet { clearEvidence(); return false }
  // Unrelated sound is not a release or a fresh piano attack. In particular,
  // it must not rearm a held key and run through repeated notes.
  if !pitches.isEmpty && relevantPitches(pitches).isEmpty { chordStable = [:]; stable = 0; candidate = nil; return false }
  if attack { blockedPitches = []; absentFrames = [:]; chordStable = [:] }
  observeRelease(pitches)
  for midi in Set(chordStable.keys).union(pitches) {
   chordStable[midi] = pitches.contains(midi) ? (chordStable[midi] ?? 0)+1 : 0
  }
  let expected = Set(current.tones.filter { hands.includes($0.hand) }.map(\.midi))
  let requested = Set(remainingTones.map(\.midi))
  let confirmed = requested.filter { !blockedPitches.contains($0) && chordStable[$0,default:0] >= Recognition.matchingFrames }
  for midi in confirmed.sorted() { storeAnswer(expected:midi,heard:midi) }
  var answered = !confirmed.isEmpty
  if advanceOnAttempt {
   let extras = pitches.subtracting(expected).subtracting(stepHeard).filter {
    chordStable[$0,default:0] >= Recognition.matchingFrames && !ringingPitches.contains($0) && (!blockedPitches.contains($0) || attack)
   }
   for heard in extras.sorted() {
    guard let target = remainingTones.min(by:{ abs($0.midi-heard) < abs($1.midi-heard) }) else { break }
    guard SongMistakePolicy.isNearby(heard,to:target.midi) else { continue }
    storeAnswer(expected:target.midi,heard:heard); answered = true
   }
  }
  if answered { return finishAnswer() }
  if !advanceOnAttempt, let wrong = SongMistakePolicy.relevant(pitches.subtracting(expected),expected:expected).sorted().first(where:{ chordStable[$0,default:0] >= Recognition.matchingFrames }) { wrongMidi = wrong }
  return false
 }
 private mutating func clearEvidence() {
  waitingForRelease = false; stable = 0; candidate = nil
  blockedPitches = []; absentFrames = [:]; chordStable = [:]; ringingPitches = []
 }
 private mutating func observeRelease(_ pitches: Set<Int>) {
  for midi in blockedPitches.union(ringingPitches) {
   absentFrames[midi] = pitches.contains(midi) ? 0 : (absentFrames[midi] ?? 0)+1
   if absentFrames[midi,default:0] >= 2 { blockedPitches.remove(midi); ringingPitches.remove(midi); absentFrames.removeValue(forKey:midi) }
  }
 }
 private mutating func storeAnswer(expected: Int,heard: Int) {
  results[position,default:[:]][expected] = SongPitchAttempt(expected:expected,heard:heard)
  acceptedPitches.insert(expected); ringingPitches.insert(heard); lastAcceptedMidi = heard
 }
 private mutating func finishAnswer() -> Bool {
  wrongMidi = nil; candidate = nil; stable = 0; waitingForRelease = true
  guard remainingTones.isEmpty else { return true }
  blockedPitches.formUnion(stepHeard); absentFrames = [:]; chordStable = [:]
  acceptedPitches = []; position += 1; skipInactive()
  if position == range.upperBound {
   completedLoops += 1
   if repeats { position = range.lowerBound; results = [:]; skipInactive(); if position < range.upperBound { status = .playing } }
   else { status = .finished }
  }
  return true
 }
 private mutating func skipInactive() {
  while position < range.upperBound && requiredTones(at:position).isEmpty { position += 1 }
  if position == range.upperBound { status = .finished }
 }
}

// Keyboard geometry uses white-key units so black keys sit between the
// correct white keys, with no black key between mi/fa or si/do.
struct SongKeyboardLayout {
 let whiteKeys: [Int]
 let blackKeys: [Int]
 init(notes: [SheetNote], extraMIDIs: [Int] = []) {
  let pitches = notes.flatMap { $0.tones.map(\.midi) }+extraMIDIs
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

enum SongPracticeMode: String, CaseIterable {
 case listenAndPlay = "Listen & play", practiceOnly = "Practice only", followSheet = "Follow sheet"
 var loopsWithoutDemo: Bool { self != .listenAndPlay }
 var instructions: String {
  switch self {
  case .listenAndPlay: return "The app plays once, then you play once. Each nearby recognized attempt moves on: correct notes stay green and wrong notes stay red. Review the whole passage during the next demonstration, then try for all green."
  case .followSheet: return "Follow the whole song like a paper music sheet. Each detected note or chord moves the highlight to the next step, whatever pitch you play. Held keys do not keep advancing. Tap a note to restart from there. There is no pitch grading. The selected passage loops; with no selection, the full song loops."
  case .practiceOnly: return "Practice only listens to you. Each nearby recognized attempt moves on: correct notes turn green and wrong notes turn red. Unrelated pitches are ignored. It loops to the start of your selection. With no passage marked, it loops the full song. Pause stops practice."
  }
 }
}
// Demonstration handoff is guarded; practice-only mode starts input directly.
struct SongLesson {
 enum Phase: Equatable { case idle, demonstration, waitingForInput, yourTurn, paused }
 private(set) var phase: Phase = .idle
 private(set) var completedRounds = 0
 private var resumeInput = false
 private(set) var mode: SongPracticeMode = .listenAndPlay
 mutating func start(mode: SongPracticeMode = .listenAndPlay) {
  self.mode = mode; completedRounds = 0
  phase = mode.loopsWithoutDemo ? .waitingForInput : .demonstration; resumeInput = false
 }
 @discardableResult mutating func demonstrationFinished() -> Bool {
  guard phase == .demonstration else { return false }
  phase = .waitingForInput; return true
 }
 mutating func microphoneStarted() { if phase == .waitingForInput { phase = .yourTurn } }
 @discardableResult mutating func partCompleted() -> Bool {
  guard phase == .yourTurn else { return false }
  completedRounds += 1
  phase = mode.loopsWithoutDemo ? .yourTurn : .demonstration
  return mode == .listenAndPlay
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
 var staffLayout: SongStaffLayout?
 var leftHandClef: SongClef?
 var effectiveLeftClef: SongClef { leftHandClef ?? .bass }
 var usesGrandStaff: Bool { staffLayout == .grand || notes.flatMap(\.tones).contains { $0.hand == .left } }
 var reviewNotes: [String] = []
 private(set) var measures: [SheetMeasure]
 private var order: [Int]
 private var nextNoteID: Int
 init(song: PracticeSong) {
  title = song.title; beatsPerBar = song.beatsPerBar; keySignature = song.keySignature; staffLayout = song.staffLayout; leftHandClef = song.leftHandClef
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
  title = "New song"; beatsPerBar = 3; keySignature = .cMajor; staffLayout = nil; leftHandClef = .treble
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
 mutating func update(_ id: Int, midi: Int? = nil, beats: Double? = nil, syllable: String? = nil, restBefore: Double? = nil, tiedFromPrevious: Bool? = nil, hand: SongHand? = nil, chord: [HandPitch]? = nil) {
  guard let b = measures.firstIndex(where: { $0.notes.contains { $0.id == id } }), let n = measures[b].notes.firstIndex(where: { $0.id == id }) else { return }
  if let midi { measures[b].notes[n].midi = min(108,max(21,midi)) }
  if let beats, SongNoteDuration(rawValue:beats) != nil { measures[b].notes[n].beats = beats }
  if let syllable { measures[b].notes[n].syllable = syllable }
  if let restBefore, restBefore == 0 || SongNoteDuration(rawValue:restBefore) != nil { measures[b].notes[n].restBefore = restBefore }
  if let tiedFromPrevious { measures[b].notes[n].tiedFromPrevious = tiedFromPrevious }
  if let hand { measures[b].notes[n].hand = hand }
  if let chord { measures[b].notes[n].chord = Array(chord.prefix(7)) }
  normalizeTies()
 }
 @discardableResult mutating func insert(relativeTo id: Int?, before: Bool, midi: Int, beats: Double, hand: SongHand = .right) -> Int {
  let note = SheetNote(id:nextNoteID,midi:min(108,max(21,midi)),beats:SongNoteDuration(rawValue:beats)?.rawValue ?? 1,syllable:"",hand:hand)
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
 @discardableResult mutating func addBar(midi: Int = 60, hand: SongHand = .right) -> Int {
  let barID = (measures.map(\.id).max() ?? -1)+1
  let note = SheetNote(id:nextNoteID,midi:min(108,max(21,midi)),beats:1,syllable:"",hand:hand)
  nextNoteID += 1; measures.append(SheetMeasure(id:barID,notes:[note],rest:0)); order.append(barID)
  return note.id
 }
 func canTie(_ id: Int?,tone: HandPitch? = nil) -> Bool {
  let all = notes
  guard let index = all.firstIndex(where:{ $0.id == id }), index > 0 else { return false }
  let note = all[index], previous = all[index-1]
  let target = tone ?? HandPitch(midi:note.midi,hand:note.hand)
  guard previous.tones.contains(where:{ $0.midi == target.midi && $0.hand == target.hand }), note.restBefore == 0 else { return false }
  if let bar = bar(for:previous.id), bar.notes.last?.id == previous.id && bar.rest > 0 { return false }
  return true
 }
 private mutating func normalizeTies() {
  for b in measures.indices {
   for n in measures[b].notes.indices {
    let id = measures[b].notes[n].id
    if measures[b].notes[n].tiedFromPrevious && !canTie(id) { measures[b].notes[n].tiedFromPrevious = false }
    for t in measures[b].notes[n].chord.indices {
     let tone = measures[b].notes[n].chord[t]
     if tone.tiedFromPrevious && !canTie(id,tone:tone) { measures[b].notes[n].chord[t].tiedFromPrevious = false }
    }
   }
  }
 }
 func song() -> PracticeSong {
  let bars = Dictionary(uniqueKeysWithValues:measures.map { ($0.id,$0) })
  let cleanTitle = title.trimmingCharacters(in:.whitespacesAndNewlines)
  return PracticeSong(beatsPerBar:beatsPerBar,keySignature:keySignature,staffLayout:staffLayout,leftHandClef:leftHandClef,title:cleanTitle.isEmpty ? "Untitled song" : cleanTitle,measures:measures,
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
 static func toneAccidentals(measures: [SheetMeasure],key: SongKey) -> [Int:[Int:String]] {
  var symbols: [Int:[Int:String]] = [:]
  for bar in measures {
   var state: [SongHand:[Int:Int]] = [:]
   for note in bar.notes {
    for tone in note.tones {
     let natural = naturalPitch(tone.midi,key:key), accidental = tone.midi-natural
     let prior = state[tone.hand]?[natural] ?? defaultAccidental(natural,key:key)
     if accidental != prior { symbols[note.id,default:[:]][tone.midi] = symbol(accidental) }
     state[tone.hand,default:[:]][natural] = accidental
    }
   }
  }
  return symbols
 }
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

// A shared playback step may split a held bass note several times. Reconstruct
// each hand's written lengths independently, keeping one horizontal time axis.
struct SongStaffSymbol: Equatable {
 let step: Int
 let lastStep: Int
 let hand: SongHand
 let midi: Int?
 let beats: Double
 let tieFromStep: Int?
}
extension SongNotation {
 static func staffSymbols(notes: [SheetNote], measureEnds: Set<Int>, trailingRests: [Int:Double]) -> [SongStaffSymbol] {
  var symbols: [SongStaffSymbol] = []
  var consumed: [Int:Set<Int>] = [:], silent: [SongHand:Set<Int>] = [:], previousHead: [Int:Int] = [:]
  for index in notes.indices {
   let note = notes[index]
   for hand in SongHand.allCases {
    let tones = note.tones.filter { $0.hand == hand }
    if tones.isEmpty {
     guard silent[hand]?.contains(index) != true else { continue }
     var total = note.beats, last = index, best = index, beats = note.beats
     while last+1 < notes.count && !measureEnds.contains(notes[last].id) && notes[last+1].restBefore == 0 && (trailingRests[notes[last].id] ?? 0) == 0 && !notes[last+1].tones.contains(where:{ $0.hand == hand }) {
      last += 1; total += notes[last].beats
      if SongNoteDuration(rawValue:total) != nil { best = last; beats = total }
     }
     for step in index...best { silent[hand,default:[]].insert(step) }
     symbols.append(SongStaffSymbol(step:index,lastStep:best,hand:hand,midi:nil,beats:beats,tieFromStep:nil))
    }
    for tone in tones {
     let voice = tone.midi+(hand == .left ? 0 : 128)
     guard consumed[index]?.contains(voice) != true else { continue }
     var total = note.beats, last = index, best = index, beats = note.beats
     while last+1 < notes.count && !measureEnds.contains(notes[last].id) && notes[last+1].restBefore == 0 && (trailingRests[notes[last].id] ?? 0) == 0 && notes[last+1].tones.contains(where:{ $0.midi == tone.midi && $0.hand == hand && $0.tiedFromPrevious }) {
      last += 1; total += notes[last].beats
      if SongNoteDuration(rawValue:total) != nil { best = last; beats = total }
     }
     for step in index...best { consumed[step,default:[]].insert(voice) }
     let tied = index > 0 && tone.tiedFromPrevious && note.restBefore == 0 && (trailingRests[notes[index-1].id] ?? 0) == 0 && notes[index-1].tones.contains { $0.midi == tone.midi && $0.hand == hand }
     symbols.append(SongStaffSymbol(step:index,lastStep:best,hand:hand,midi:tone.midi,beats:beats,tieFromStep:tied ? previousHead[voice] : nil))
     previousHead[voice] = index
    }
   }
  }
  return symbols
 }
}


struct ChordKeyFeedback {
 private(set) var pitches: Set<Int> = []
 private(set) var correct: Set<Int> = []
 private(set) var strikeSerial = 0
 mutating func clear() { pitches = []; correct = [] }
 mutating func observe(_ heard: Set<Int>,expected: Set<Int>,quiet: Bool,attack: Bool) {
  if quiet { clear(); return }
  if heard != pitches || attack { strikeSerial += 1 }
  // Keep the accepted, still-held key green after the cursor advances.
  let held = attack ? Set<Int>() : pitches.intersection(heard)
  correct = correct.intersection(held).union(heard.intersection(expected))
  pitches = heard
 }
}

// Pitch-independent strike gate. Stability rejects isolated detections; the
// cooldown groups rolled chord tones and attack/analysis delays into one step.
struct SheetFollowDetector {
 private var candidate: Set<Int> = []
 private var stable = 0
 private var latched: Set<Int> = []
 private var armed = true
 private var pendingAttack = false
 private var lastStrike = -Double.infinity
 mutating func reset(requireRelease: Bool = false) {
  self = Self(); armed = !requireRelease
 }
 mutating func observe(pitches: Set<Int>, quiet: Bool, attack: Bool, time: Double) -> Bool {
  if quiet { candidate = []; stable = 0; armed = true; pendingAttack = false; latched = []; return false }
  pendingAttack = pendingAttack || (attack && time-lastStrike >= 0.20)
  guard !pitches.isEmpty else { candidate = []; stable = 0; return false }
  if pitches == candidate { stable += 1 } else { candidate = pitches; stable = 1 }
  guard stable >= Recognition.matchingFrames, time-lastStrike >= 0.20 else { return false }
  // A changed pitch can identify a legato strike; adding another chord tone
  // while the first is still sounding cannot consume the next score step.
  let changed = !latched.isEmpty && pitches.isDisjoint(with:latched)
  guard armed || pendingAttack || changed else { return false }
  armed = false; pendingAttack = false; latched = pitches; lastStrike = time
  return true
 }
}

// Prefer complete measures on a system, splitting only measures wider than it.
enum SongSheetRows {
 static func make(notes: [SheetNote], measureEnds: Set<Int>, width: Double) -> [Range<Int>] {
  let capacity = max(1,Int((max(180,width)-114)/66))
  var rows: [Range<Int>] = [], start = 0
  while start < notes.count {
   let limit = min(notes.count,start+capacity)
   let end = limit == notes.count ? limit : ((start..<limit).last { measureEnds.contains(notes[$0].id) }.map { $0+1 } ?? limit)
   rows.append(start..<end); start = end
  }
  return rows
 }
}
