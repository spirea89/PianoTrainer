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
let song = PracticeSong.christmasMelodyLegacy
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
// Selected passages retain global staff positions, including repeat occurrences.
check(SongPassage.range(nil,count:84) == 0..<84, "Full song remains available")
check(SongPassage.range(3...7,count:84) == 3..<8, "Inclusive passage endpoints")
check(SongPassage.range(5...5,count:84) == 5..<6, "Single-note passage")
check(SongPassage.range(-4...200,count:84) == 0..<84, "Clamp passage bounds")
check(SongPassage.range(nil,count:0).isEmpty, "Empty passage bounds")
var passage = SongPractice(notes:song.playback,selection:3...7)
check(passage.current?.id == song.playback[3].id && passage.position == 3, "Passage preview starts at selected first note")
passage.start(selection:3...7)
for i in 3...7 {
 passage.hear(nil,quiet:true,tuning:[:])
 let hz = 440*pow(2,Double(song.playback[i].midi-69)/12)
 for _ in 0..<Recognition.matchingFrames { passage.hear(hz,quiet:false,tuning:[:]) }
}
check(passage.status == .finished && passage.position == 8 && passage.notesCompleted == 5, "Practice ends exactly at selected last note")
passage.start(selection:3...7,repeatPassage:true)
for _ in 0..<2 {
 for i in 3...7 {
  passage.hear(nil,quiet:true,tuning:[:])
  let hz = 440*pow(2,Double(song.playback[i].midi-69)/12)
  for _ in 0..<Recognition.matchingFrames { passage.hear(hz,quiet:false,tuning:[:]) }
 }
}
check(passage.status == .playing && passage.position == 3 && passage.completedLoops == 2, "Practice loops selected passage without losing full score")
passage.pause(); passage.resume()
check(passage.position == 3 && passage.range == 3..<8, "Pause/resume preserves passage")
passage.start()
check(passage.range == 0..<84 && passage.position == 0, "Return to full-song practice")
var one = SongPractice(notes:[target])
one.start(selection:0...0,repeatPassage:true)
for _ in 0..<Recognition.matchingFrames { one.hear(c,quiet:false,tuning:[:]) }
for _ in 0..<10 { one.hear(c,quiet:false,tuning:[:]) }
check(one.completedLoops == 1, "Held note cannot repeatedly pass a single-note loop")
one.hear(nil,quiet:true,tuning:[:])
for _ in 0..<Recognition.matchingFrames { one.hear(c,quiet:false,tuning:[:]) }
check(one.completedLoops == 2, "Single-note loop accepts release and replay")
let plan = MelodyPlan(song:song,selection:29...30,bpm:120)
check(plan.events.count == 3 && plan.events[1].midi == nil, "Listening includes printed rest across opening repeat")
check(abs(plan.duration-2) < 0.0001, "Listening respects selected note lengths and rest")
check(plan.position(at:0) == 29 && plan.position(at:1.1) == nil && plan.position(at:1.6) == 30, "Playback cursor follows note and rest timeline")
check(plan.position(at:plan.duration) == nil, "Playback ends at passage boundary")
let slower = MelodyPlan(song:song,selection:29...30,bpm:60)
check(abs(slower.duration-2*plan.duration) < 0.0001, "Tempo changes playback duration")
let rendered = plan.samples(rate:8000)
check(rendered.count == 16000, "In-memory playback has expected frame count")
check(Pitch.rms(Array(rendered[1000..<2000])) > 0.01, "Selected note produces audible waveform")
check(rendered[8000..<12000].allSatisfy { $0 == 0 }, "Printed rest produces silence")
check(rendered.first == 0 && rendered.last == 0, "Note envelopes avoid loop seam clicks")
let onePlan = MelodyPlan(song:song,selection:0...0,bpm:90)
let synthesized = onePlan.samples(rate:44100)
let synthPitch = Pitch.detect(Array(synthesized.prefix(4096)),rate:44100)
check(synthPitch != nil && abs(1200*log2((synthPitch ?? 1)/293.6648)) < 25, "Synthesized melody plays the expected re 4")
let fullPlan = MelodyPlan(song:song,selection:nil,bpm:90)
check(fullPlan.events.compactMap(\.position).count == 84, "Full-song listening includes every playback note")
var joinedLoop = SongPractice(notes:[target,nextNote])
joinedLoop.start(repeatPassage:true)
for hz in [c,d,c] {
 for _ in 0..<Recognition.matchingFrames { joinedLoop.hear(hz,quiet:false,tuning:[:]) }
}
check(joinedLoop.completedLoops == 1 && joinedLoop.position == 1, "Different pitch crosses passage loop boundary without requiring silence")
check(SongPassage.movingStart(3...10,to:5,count:84) == 5...10, "Move start cut without moving end")
check(SongPassage.movingStart(3...10,to:-10,count:84) == 0...10, "Start cut clamps at song beginning")
check(SongPassage.movingStart(3...10,to:50,count:84) == 10...10, "Start cannot cross end cut")
check(SongPassage.movingEnd(3...10,to:8,count:84) == 3...7, "End cut is the exclusive boundary after last note")
check(SongPassage.movingEnd(3...10,to:100,count:84) == 3...83, "End cut clamps at song end")
check(SongPassage.movingEnd(3...10,to:0,count:84) == 3...3, "End cannot cross start cut")
let joined = MelodyPlan(song:song,selection:0...1,bpm:120,articulation:.legato)
let detached = MelodyPlan(song:song,selection:0...1,bpm:120,articulation:.nonLegato)
check(joined.duration == detached.duration, "Articulation does not change tempo or passage length")
check(joined.soundingDuration(at:0) > joined.events[0].duration, "Legato overlaps connected note releases")
check(detached.soundingDuration(at:0) < detached.events[0].duration, "Non-legato leaves a note gap")
check(joined.soundingDuration(at:1) == joined.events[1].duration, "Legato ends at selected passage boundary")
let joinedSamples = joined.samples(rate:8000), detachedSamples = detached.samples(rate:8000)
check(Pitch.rms(Array(joinedSamples[3800..<4000])) > 0.001, "Legato remains audible just before next note")
check(detachedSamples[3800..<4000].allSatisfy { $0 == 0 }, "Non-legato leaves silence before next note")
check(joinedSamples.count == detachedSamples.count && joinedSamples.last == 0, "Legato loop buffer retains length and silent seam endpoint")
let joinedRest = MelodyPlan(song:song,selection:29...30,bpm:120,articulation:.legato)
let joinedRestSamples = joinedRest.samples(rate:8000)
check(joinedRest.soundingDuration(at:0) == joinedRest.events[0].duration, "Legato never overlaps a printed rest")
check(joinedRestSamples[8000..<12000].allSatisfy { $0 == 0 }, "Legato preserves printed rest silence")
let keyboard = SongKeyboardLayout(notes:song.playback)
check(keyboard.whiteKeys.first == 60 && keyboard.whiteKeys.last == 76, "Song keyboard covers do 4 through mi 5")
check(keyboard.center(of:60) == 0.5 && keyboard.center(of:61) == 1 && keyboard.center(of:62) == 1.5, "Do-sharp is between do and re")
check(keyboard.center(of:66) == 4 && keyboard.center(of:65) == 3.5 && keyboard.center(of:67) == 4.5, "Fa-sharp is between fa and sol")
check(!keyboard.blackKeys.contains(65) && !keyboard.blackKeys.contains(72), "No black key between mi/fa or si/do")
check(song.playback.allSatisfy { keyboard.center(of:$0.midi) != nil }, "Every song note has a visible keyboard key")
check(detached.pressedKeys(at:0.2) == Set([62]), "Keyboard lights the sounding re 4")
check(detached.pressedKeys(at:0.49).isEmpty, "Keyboard releases in non-legato gaps")
check(joined.pressedKeys(at:0.51) == Set([62,67]), "Keyboard shows both keys during legato overlap")
check(joined.pressedKeys(at:0.56) == Set([67]), "Keyboard releases previous legato key after overlap")
check(joinedRest.pressedKeys(at:1.1).isEmpty, "Keyboard releases every key for printed rests")
check(joined.pressedKeys(at:-0.1).isEmpty && joined.pressedKeys(at:joined.duration).isEmpty, "Keyboard has no pressed key outside playback")
check(plan.pressedKeys(at:1.6) == Set([62]), "Keyboard follows selection across opening repeat")
var lesson = SongLesson()
lesson.start()
check(lesson.phase == .demonstration && lesson.completedRounds == 0, "Practice begins with the app example")
check(!lesson.partCompleted(), "Example playback cannot complete a student round")
check(lesson.demonstrationFinished() && lesson.phase == .waitingForInput, "Natural demo completion requests student input")
lesson.microphoneStarted()
check(lesson.phase == .yourTurn, "Microphone readiness starts student's turn")
check(!lesson.demonstrationFinished(), "Duplicate demo completion cannot restart input")
check(lesson.partCompleted() && lesson.completedRounds == 1 && lesson.phase == .demonstration, "Completed passage returns to app example")
lesson.pause()
check(!lesson.demonstrationFinished() && lesson.phase == .paused, "Paused example cannot auto-start microphone")
lesson.resume()
check(lesson.phase == .demonstration, "Resume interrupted example replays it")
lesson.demonstrationFinished(); lesson.microphoneStarted(); lesson.pause(); lesson.resume()
check(lesson.phase == .waitingForInput && lesson.completedRounds == 1, "Resume student's turn preserves completed round count")
lesson.pause(); lesson.microphoneStarted()
check(lesson.phase == .paused, "Late microphone callback cannot restart paused lesson")
var keys = PracticeKeyFeedback()
keys.observe(c,quiet:false,expected:60,tuning:[:],attack:true)
check(keys.note == RecognizedPianoNote(midi:60,correct:true), "Correct recognized key is green")
keys.observe(c,quiet:false,expected:62,tuning:[:],attack:false)
check(keys.note?.correct == true, "Accepted held key stays green when staff advances")
keys.observe(nil,quiet:false,expected:62,tuning:[:],attack:false)
check(keys.note == nil, "No pitch clears displayed key")
keys.observe(c,quiet:false,expected:62,tuning:[:],attack:false)
check(keys.note?.correct == true, "Brief pitch dropout does not punish held accepted key")
keys.observe(c,quiet:false,expected:62,tuning:[:],attack:true)
check(keys.note == RecognizedPianoNote(midi:60,correct:false), "New wrong strike on same key turns red")
keys.observe(d,quiet:false,expected:62,tuning:[:],attack:true)
check(keys.note == RecognizedPianoNote(midi:62,correct:true), "Corrected note lights correct key")
keys.observe(nil,quiet:true,expected:62,tuning:[:],attack:false)
check(keys.note == nil, "Silence releases practice keyboard")
let tuned = c*1.03
check(RecognizedPianoNote.resolve(tuned,quiet:false,expected:60,tuning:[60:tuned])?.correct == true, "Recognized-key feedback honors calibration")
check(RecognizedPianoNote.resolve(.nan,quiet:false,expected:60,tuning:[:]) == nil, "Invalid frequency cannot highlight a key")
let wrongOctave = RecognizedPianoNote.resolve(c/2,quiet:false,expected:60,tuning:[:])
check(wrongOctave == RecognizedPianoNote(midi:48,correct:false), "Wrong octave is identified rather than accepted")
let expanded = SongKeyboardLayout(notes:song.playback,extraMIDIs:[48,84])
check(expanded.center(of:48) != nil && expanded.center(of:84) != nil, "Practice keyboard covers recognized notes outside song range")
// A full selected part, with no autonomous note skipping, drives the next demo.
var turns = SongLesson(), selected = SongPractice(notes:song.playback)
turns.start(); turns.demonstrationFinished(); turns.microphoneStarted(); selected.start(selection:3...5)
for i in 3...5 {
 selected.hear(nil,quiet:true,tuning:[:])
 let hz = 440*pow(2,Double(song.playback[i].midi-69)/12)
 for _ in 0..<Recognition.matchingFrames { selected.hear(hz,quiet:false,tuning:[:]) }
 if i < 5 { check(selected.status == .playing && turns.completedRounds == 0, "Partial performance cannot replay example") }
}
check(selected.status == .finished && turns.partCompleted() && turns.completedRounds == 1, "Only whole selected passage completes the alternating round")
let originalSong = PracticeSong.christmasMelodyLegacy
var draft = SongDraft(song:originalSong)
check(draft.song().playback == originalSong.playback && draft.notes.count == 54, "Editor round-trip preserves opening repeat and written score")
check(draft.song().measures.map(\.rest) == originalSong.measures.map(\.rest), "Editor round-trip preserves printed rests")
draft.update(0,midi:64,beats:0.5,syllable:"changed")
let changedSong = draft.song()
check(changedSong.playback.filter { $0.id == 0 }.allSatisfy { $0.midi == 64 && $0.beats == 0.5 && $0.syllable == "changed" }, "Editing written note updates both repeated occurrences")
check(originalSong.playback.first?.midi == 62 && originalSong.playback.first?.beats == 1, "Draft editing never mutates source song")
let inserted = draft.insert(relativeTo:0,before:true,midi:66,beats:0.25)
check(draft.notes.first?.id == inserted && draft.song().playback.count == 86, "Insert before pickup is mirrored in repeat")
check(draft.song().playback.filter { $0.id == inserted }.count == 2, "Inserted note has one stable written ID across repeat")
_ = draft.delete(inserted)
check(draft.song().playback == changedSong.playback, "Deleting inserted note restores edited playback order")
_ = draft.delete(0)
check(draft.song().playback.count == 82 && !draft.song().playback.contains { $0.id == 0 }, "Deleting written pickup removes both occurrences")
for note in draft.notes { _ = draft.delete(note.id) }
check(draft.notes.isEmpty && draft.song().playback.isEmpty, "Deleting all notes leaves safe empty draft")
let rebuiltID = draft.insert(relativeTo:nil,before:false,midi:60,beats:1)
check(draft.song().playback.count == 1 && draft.note(rebuiltID)?.midi == 60, "Empty draft can accept first note again")
var fresh = SongDraft()
check(fresh.keySignature == .cMajor && fresh.notes.first?.midi == 60, "New song begins in C major with do 4")
fresh.title = "My practice"; fresh.beatsPerBar = 4
let freshID = fresh.notes[0].id
fresh.update(freshID,midi:72,beats:3)
let after = fresh.insert(relativeTo:freshID,before:false,midi:67,beats:0.75)
check(fresh.notes.map(\.id) == [freshID,after], "Insert after selected note preserves order")
let barID = fresh.addBar(midi:69)
let freshSong = fresh.song()
check(freshSong.title == "My practice" && freshSong.beatsPerBar == 4 && freshSong.keySignature == .cMajor, "Created song retains title and notation settings")
check(freshSong.measures.count == 2 && freshSong.playback.last?.id == barID, "Add bar appends playable note")
check(Set(fresh.notes.map(\.id)).count == fresh.notes.count, "Editor IDs remain unique")
let editedPlan = MelodyPlan(song:freshSong,selection:nil,bpm:60)
check(abs(editedPlan.duration-4.75) < 0.0001 && editedPlan.events.first?.midi == 72, "Edited pitches and durations drive synthesized playback")
var editedPractice = SongPractice(notes:freshSong.playback); editedPractice.start()
for _ in 0..<Recognition.matchingFrames { editedPractice.hear(523.251,quiet:false,tuning:[:]) }
check(editedPractice.position == 1, "Edited pitch drives practice matching")
fresh.update(freshID,midi:200,beats:-1)
check(fresh.note(freshID)?.midi == 108 && fresh.note(freshID)?.beats == 3, "Editor clamps pitch and ignores unsupported duration")
fresh.title = "  "
check(fresh.song().title == "Untitled song", "Blank song title has usable fallback")
check(SongNoteDuration.dottedHalf.baseBeats == 2 && SongNoteDuration.dottedHalf.dotted, "Dotted half notation uses hollow head and dot")
check(SongNoteDuration.sixteenth.flags == 2 && SongNoteDuration.whole.baseBeats == 4, "Sixteenth and whole note notation metadata")
let accidentalBar = SheetMeasure(id:0,notes:[SheetNote(id:0,midi:66,beats:1,syllable:""),SheetNote(id:1,midi:65,beats:1,syllable:""),SheetNote(id:2,midi:66,beats:1,syllable:"")],rest:0)
let gAccidentals = SongNotation.accidentalChanges(measures:[accidentalBar],key:.gMajor)
check(gAccidentals[0] == nil && gAccidentals[1] == "♮" && gAccidentals[2] == "♯", "Edited F-natural cancels signature and following F-sharp restores it")
let cAccidentals = SongNotation.accidentalChanges(measures:[accidentalBar],key:.cMajor)
check(cAccidentals[0] == "♯" && cAccidentals[1] == "♮", "C-major editor renders sharp and natural changes")
func importFails(_ value: Any) -> Bool {
 do { _ = try SongFile.decode(JSONSerialization.data(withJSONObject:value)); return false } catch { return true }
}
let importedData = try! SongFile.encode(song)
let imported = try! SongFile.decode(importedData)
check(imported.song.playback == song.playback, "JSON round trip preserves complete Christmas playback, repeats, and rests")
check(SongFile.midi("Bb4") == 70 && SongFile.midi("B♭4") == 70 && SongFile.midi("F#4") == 66, "Import accepts standard sharp and flat spellings")
check(SongFile.midi("C4") == 60 && SongFile.midi("C5") == 72 && SongFile.midi("C0") == nil && SongFile.midi("H4") == nil, "Import octave and pitch range validation")
var file: [String:Any] = ["version":1,"title":"Photo melody","keySignature":"F major","beatsPerBar":2,"measures":[["notes":[["pitch":"Bb4","beats":0.75,"restBefore":0.5,"uncertain":true],["pitch":"Bb4","beats":0.25,"tiedFromPrevious":true]]]],"reviewNotes":["Check the photo"]]
let photoSong = try! SongFile.decode(JSONSerialization.data(withJSONObject:file))
check(photoSong.song.keySignature == .fMajor && photoSong.song.beatsPerBar == 2 && photoSong.song.playback[0].midi == 70, "Photo example imports F major, 2/4, and B-flat")
check(photoSong.reviewNotes.count == 2 && photoSong.song.playback[0].restBefore == 0.5, "Uncertain notes and leading rests survive import")
let tiePlan = MelodyPlan(song:photoSong.song,selection:nil,bpm:60,articulation:.nonLegato)
check(tiePlan.events.count == 3 && tiePlan.pressedKeys(at:0.2).isEmpty, "Leading photo rest remains silent")
check(tiePlan.soundingDuration(at:1) == 1 && tiePlan.soundingDuration(at:2) == 0, "Tie sustains as one tone even in non-legato mode")
check(tiePlan.isTiedContinuation(at:1), "Playback cursor knows tied continuation is not another strike")
var tiePractice = SongPractice(notes:photoSong.song.playback); tiePractice.start()
for _ in 0..<Recognition.matchingFrames { tiePractice.hear(466.1638,quiet:false,tuning:[:]) }
check(tiePractice.status == .finished && tiePractice.notesCompleted == 2, "Untimed practice accepts tied notes with one key strike")
var tieDraft = SongDraft(song:photoSong.song)
tieDraft.update(0,midi:69)
check(tieDraft.notes[1].tiedFromPrevious == false, "Editing pitch removes invalid following tie")
check(SongNotation.naturalPitch(70,key:.fMajor) == 71 && SongNotation.defaultAccidental(71,key:.fMajor) == -1, "F-major staff uses B-flat spelling")
file["version"] = 99; check(importFails(file), "Unsupported file version is rejected"); file["version"] = 1
file["playbackOrder"] = [9]; check(importFails(file), "Out-of-range repeat reference is rejected"); file.removeValue(forKey:"playbackOrder")
file["measures"] = [["notes":[["pitch":"D4","beats":0.3]]]]; check(importFails(file), "Unsupported imported duration is rejected")
file["measures"] = [["notes":[["pitch":"D4","beats":1,"tiedFromPrevious":true]]]]; check(importFails(file), "First note cannot tie from missing music")
file["measures"] = [["notes":[["pitch":"D4","beats":1],["pitch":"E4","beats":1,"tiedFromPrevious":true]]]]; check(importFails(file), "Ties cannot connect different pitches")
file["measures"] = [["notes":[]]]; check(importFails(file), "Unrepresentable rest-only bars produce an error, not silent omissions")
file["measures"] = [["notes":[["pitch":"C4","beats":4]]]]; file["playbackOrder"] = [Int](repeating:0,count:65)
check(importFails(file), "Overlong repeated audio is rejected before synthesis")
let fenced = Data(("```json\n"+String(data:importedData,encoding:.utf8)!+"\n```").utf8)
check((try? SongFile.decode(fenced).song.playback.count) == 84, "Pasted ChatGPT JSON fences are accepted")
check((try? SongFile.decode(Data(repeating:32,count:SongFile.maxBytes+1))) == nil, "Oversized import is rejected")
let longTieSong = PracticeSong(title:"Held ending",measures:[SheetMeasure(id:0,notes:[SheetNote(id:0,midi:60,beats:3,syllable:""),SheetNote(id:1,midi:60,beats:3,syllable:"",tiedFromPrevious:true)],rest:0)],playback:[SheetNote(id:0,midi:60,beats:3,syllable:""),SheetNote(id:1,midi:60,beats:3,syllable:"",tiedFromPrevious:true)])
let longTie = MelodyPlan(song:longTieSong,selection:nil,bpm:60)
check(longTie.soundingDuration(at:0) == 6 && longTie.pressedKeys(at:5) == Set([60]), "Silent Night style ending sustains across two dotted half notes")
// Two-hand steps preserve simultaneous playback and collect microphone keys
// separately, without advancing early or requiring a fixed hand order.
let twoHandJSON = Data("""
{"version":2,"title":"Two hands","keySignature":"C major","beatsPerBar":3,"measures":[{"notes":[{"pitch":"E4","beats":1,"hand":"right","chord":[{"pitch":"C3","hand":"left"}]},{"pitch":"G3","beats":1,"hand":"left"},{"pitch":"G4","beats":1,"hand":"right"}]}]}
""".utf8)
let twoHands = try! SongFile.decode(twoHandJSON).song
check(twoHands.playback[0].tones == [HandPitch(midi:64,hand:.right),HandPitch(midi:48,hand:.left)], "Import preserves hand and chord assignment")
let twoRoundtrip = try! SongFile.decode(SongFile.encode(twoHands)).song
check(twoRoundtrip.playback == twoHands.playback, "Hand/chord JSON roundtrip")
let bothPlan = MelodyPlan(song:twoHands,selection:nil,bpm:60)
check(bothPlan.pressedKeys(at:0.2) == Set([48,64]) && bothPlan.duration == 3, "Chord pitches sound together without extending the step")
let leftPlan = MelodyPlan(song:twoHands,selection:nil,bpm:60,hands:.left)
check(leftPlan.pressedKeys(at:0.2) == Set([48]) && leftPlan.pressedKeys(at:2.2).isEmpty && leftPlan.duration == 3, "Hand-only playback preserves the other hand's silent time")
let twoAudio = bothPlan.samples(rate:8000)
check(twoAudio.allSatisfy { $0.isFinite && abs($0) <= 0.90001 }, "Mixed chord audio remains finite and unclipped")
let twoLayout = SongKeyboardLayout(notes:twoHands.playback)
check(twoLayout.whiteKeys.contains(48) && twoLayout.whiteKeys.contains(67), "Keyboard includes both hands")
var bothPractice = SongPractice(notes:twoHands.playback); bothPractice.start()
for _ in 0..<Recognition.matchingFrames { bothPractice.hear(440*pow(2,Double(48-69)/12),quiet:false,tuning:[:]) }
check(bothPractice.position == 0 && bothPractice.remainingTones.map(\.midi) == [64], "Left key can be answered first; chord waits for right key")
for _ in 0..<4 { bothPractice.hear(440*pow(2,Double(48-69)/12),quiet:false,tuning:[:]) }
check(bothPractice.position == 0, "Held/accepted chord key cannot complete remaining notes")
bothPractice.hear(nil,quiet:true,tuning:[:])
for _ in 0..<Recognition.matchingFrames { bothPractice.hear(440*pow(2,Double(65-69)/12),quiet:false,tuning:[:]) }
check(bothPractice.position == 0 && bothPractice.wrongMidi == 65, "Wrong chord key stays red without advancing")
for _ in 0..<Recognition.matchingFrames { bothPractice.hear(440*pow(2,Double(64-69)/12),quiet:false,tuning:[:]) }
check(bothPractice.position == 1 && bothPractice.acceptedPitches.isEmpty, "All required chord keys complete exactly one step")
var leftPractice = SongPractice(notes:twoHands.playback,hands:.left); leftPractice.start()
for midi in [48,55] { for _ in 0..<Recognition.matchingFrames { leftPractice.hear(440*pow(2,Double(midi-69)/12),quiet:false,tuning:[:]) } }
check(leftPractice.status == .finished, "Left-only practice skips right-only steps and finishes")
var rightPractice = SongPractice(notes:twoHands.playback,hands:.right); rightPractice.start()
for _ in 0..<Recognition.matchingFrames { rightPractice.hear(440*pow(2,Double(64-69)/12),quiet:false,tuning:[:]) }
check(rightPractice.position == 2, "Right-only practice skips left-only steps")
var twoDraft = SongDraft(song:twoHands)
twoDraft.update(0,hand:.left,chord:[HandPitch(midi:52,hand:.right)])
let newLeftID = twoDraft.insert(relativeTo:1,before:false,midi:53,beats:1,hand:.left)
check(twoDraft.note(newLeftID)?.hand == .left && twoDraft.song().playback[0].chord.first?.hand == .right, "Editor retains hand/chord edits and inserted hand")
let duplicateJSON = Data(String(data:twoHandJSON,encoding:.utf8)!.replacingOccurrences(of:"C3",with:"E4").utf8)
check((try? SongFile.decode(duplicateJSON)) == nil, "Duplicate piano key in a chord is rejected")
let wrongHandJSON = Data(String(data:twoHandJSON,encoding:.utf8)!.replacingOccurrences(of:"left",with:"middle").utf8)
check((try? SongFile.decode(wrongHandJSON)) == nil, "Unknown hand is rejected")
let accidentalHands = SongNotation.toneAccidentals(measures:[SheetMeasure(id:0,notes:[SheetNote(id:0,midi:61,beats:1,syllable:"",hand:.left),SheetNote(id:1,midi:60,beats:1,syllable:"",hand:.left)],rest:0)],key:.cMajor)
check(accidentalHands[0]?[61] == "♯" && accidentalHands[1]?[60] == "♮", "Bass accidentals cancel within a bar")
let heldHandJSON = Data("""
{"version":2,"title":"Hold left, change right","keySignature":"C major","beatsPerBar":3,"measures":[{"notes":[{"pitch":"E4","beats":1,"chord":[{"pitch":"C3","hand":"left"}]},{"pitch":"G4","beats":1,"chord":[{"pitch":"C3","hand":"left","tiedFromPrevious":true}]},{"pitch":"C5","beats":1,"chord":[{"pitch":"C3","hand":"left","tiedFromPrevious":true}]}]}]}
""".utf8)
let heldHands = try! SongFile.decode(heldHandJSON).song
let heldPlan = MelodyPlan(song:heldHands,selection:nil,bpm:60)
let heldLeft = heldPlan.events.firstIndex { $0.midi == 48 }!
check(heldPlan.soundingDuration(at:heldLeft) == 3 && heldPlan.pressedKeys(at:1.95) == Set([48]), "Left hand sustains over changing right-hand notes, without non-legato gaps")
check(!heldPlan.isTiedContinuation(at:1), "New right-hand note still produces an attack beside tied left hand")
let cutHeld = MelodyPlan(song:heldHands,selection:1...2,bpm:60)
check(cutHeld.pressedKeys(at:0.2) == Set([48,67]), "Selected passage reattacks a tie that starts outside its boundary")
var heldPractice = SongPractice(notes:heldHands.playback); heldPractice.start()
for midi in [48,64,67,72] { for _ in 0..<Recognition.matchingFrames { heldPractice.hear(440*pow(2,Double(midi-69)/12),quiet:false,tuning:[:]) } }
check(heldPractice.status == .finished, "Practice does not ask for a held left-hand key again while right hand changes")
var heldLeftPractice = SongPractice(notes:heldHands.playback,hands:.left); heldLeftPractice.start()
for _ in 0..<Recognition.matchingFrames { heldLeftPractice.hear(440*pow(2,Double(48-69)/12),quiet:false,tuning:[:]) }
check(heldLeftPractice.status == .finished, "Left-only sustained voice needs one strike")
var heldDraft = SongDraft(song:heldHands)
heldDraft.update(0,chord:[HandPitch(midi:50,hand:.left)])
check(heldDraft.notes[1].chord[0].tiedFromPrevious == false && heldDraft.notes[2].chord[0].tiedFromPrevious, "Editing one chord tone only cancels broken ties")
check(try! SongFile.decode(SongFile.encode(heldHands)).song.playback == heldHands.playback, "Partial chord ties survive JSON roundtrip")

// A fresh store instance simulates the next app launch. Tests only touch an
// isolated temporary directory, never the application's real library.
let libraryDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("PianoSongTests-\(UUID().uuidString)")
let libraryURL = libraryDirectory.appendingPathComponent("songs.json")
let testStore = SongLibraryStore(url:libraryURL)
check((try! testStore.load()) == nil, "First launch has no local library")
do {
 try testStore.save([.christmas,twoDraft.song(),heldHands])
 let reloaded = try SongLibraryStore(url:libraryURL).load()!
 check(reloaded.count == 3 && reloaded[2].playback == heldHands.playback && reloaded[1].playback == twoDraft.song().playback && reloaded[0].playback == PracticeSong.christmas.playback, "Fresh launch restores songs, chords, hands, and repeat order")
 try testStore.save([twoHands])
 check(try testStore.load()?.count == 1, "Deleting a song persists the remaining library")
 let before = try Data(contentsOf:libraryURL)
 do { try testStore.save([]); check(false,"Empty invalid archive should fail") } catch {}
 check(try Data(contentsOf:libraryURL) == before, "Failed save preserves the previous library")
 try Data("{broken".utf8).write(to:libraryURL)
 do { _ = try testStore.load(); check(false,"Corrupt archive should fail") } catch {}
 check(try Data(contentsOf:libraryURL) == Data("{broken".utf8), "Failed load preserves corrupt file for recovery")
 try FileManager.default.removeItem(at:libraryDirectory)
} catch { check(false,"Local library roundtrip failed: \(error)") }

// Rechecked against the supplied grand-staff photograph, including pickups,
// independently sustained bass notes, the C-sharp, and repeat barlines.
let completeChristmas = PracticeSong.christmas
check(completeChristmas.usesGrandStaff && completeChristmas.staffLayout == .grand, "Christmas is explicitly a two-staff piano score")
check(completeChristmas.playback.count == 84 && completeChristmas.measures.count == 18, "Both hands share the original melody's aligned step grid")
let bassPitches = completeChristmas.measures.map { $0.notes.flatMap(\.chord).filter { !$0.tiedFromPrevious }.map(\.midi) }
check(bassPitches == [[],[43],[48],[45],[50],[47],[52,47],[48,50],[43],[],[43,47],[50],[45,49],[50],[43],[47],[48,50],[43]], "All bass attacks and the bridge C-sharp match the photo")
check(completeChristmas.measures[8].rest == 0 && completeChristmas.measures[17].rest == 0, "Repeat dots and final barline do not introduce invented rests")
let completePlan = MelodyPlan(song:completeChristmas,selection:nil,bpm:60)
check(completePlan.duration == 72, "Complete Christmas has 72 performed quarter beats, including the repeat")
check(completePlan.pressedKeys(at:1.2) == Set([43,67]) && completePlan.pressedKeys(at:2.2) == Set([43,67]), "The first bass sol sounds with, and sustains under, the right hand")
check(completePlan.events.indices.filter { completePlan.soundingDuration(at:$0) > 0 }.count == 115, "Playback includes 84 right-hand and 31 left-hand attacks")
let completeEnds = Set(completeChristmas.measures.compactMap { $0.notes.last?.id })
let completeSymbols = SongNotation.staffSymbols(notes:completeChristmas.playback,measureEnds:completeEnds,trailingRests:[:])
let firstBass = completeSymbols.first { $0.hand == .left && $0.midi != nil }!
check(firstBass.step == 1 && firstBass.beats == 3 && firstBass.lastStep == 5, "Bass dotted half is drawn once while five right-hand notes remain aligned above it")
check(completeSymbols.contains { $0.step == 0 && $0.hand == .left && $0.midi == nil && $0.beats == 1 }, "Left pickup rest appears on the lower staff")
check(completeSymbols.filter { $0.hand == .left && $0.midi != nil }.count == 31, "Bass notation does not draw repeated tied fragments at every melody onset")
check(completeSymbols.filter { $0.hand == .right && $0.midi != nil }.count == 84, "Upper staff retains all right-hand melody attacks")
var completePractice = SongPractice(notes:completeChristmas.playback,selection:1...5); completePractice.start(selection:1...5)
for midi in [43,67] { for _ in 0..<Recognition.matchingFrames { completePractice.hear(440*pow(2,Double(midi-69)/12),quiet:false,tuning:[:]) } }
check(completePractice.position == 2 && completePractice.remainingTones.map(\.midi) == [67], "Joint onset waits for both hands; held bass is not requested again")
let grandJSON = Data("""
{"version":2,"title":"Grand staff with resting bass","staffLayout":"grand","keySignature":"C major","beatsPerBar":3,"measures":[{"notes":[{"pitch":"C4","hand":"right","beats":3}]}]}
""".utf8)
let grandImport = try! SongFile.decode(grandJSON).song
check(grandImport.usesGrandStaff && SongDraft(song:grandImport).usesGrandStaff, "Explicit two-staff layout survives a resting left hand and editing")
check(try! SongFile.decode(SongFile.encode(grandImport)).song.staffLayout == .grand, "Two-staff metadata survives JSON roundtrip")
check(SongFile.transcriptionPrompt.contains("TOP treble staff") && SongFile.transcriptionPrompt.contains("BOTTOM bass staff") && SongFile.transcriptionPrompt.contains("SAME measures"), "Photo prompt explicitly identifies simultaneous treble and bass parts")
let upgradeDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("PianoUpgradeTests-\(UUID().uuidString)")
let upgradeStore = SongLibraryStore(url:upgradeDirectory.appendingPathComponent("songs.json"))
do {
 try upgradeStore.save([.christmasMelodyLegacy])
 let upgraded = try upgradeStore.load()![0]
 check(upgraded.playback == completeChristmas.playback && upgraded.usesGrandStaff, "Old saved untouched built-in upgrades to the complete grand staff")
 var oldEdited = SongDraft(song:.christmasMelodyLegacy); oldEdited.update(0,midi:65)
 try upgradeStore.save([oldEdited.song()])
 let preserved = try upgradeStore.load()![0]
 check(preserved.playback == oldEdited.song().playback && !preserved.usesGrandStaff, "User edits to the old built-in remain unchanged")
 try FileManager.default.removeItem(at:upgradeDirectory)
} catch { check(false,"Built-in upgrade failed: \(error)") }

// A hand selects the staff, while its clef determines written position.
check(SongClef.treble.stepsAboveBottom(64,key:.cMajor) == 0, "Mi4 is on the bottom line of either treble staff")
check(SongClef.treble.stepsAboveBottom(67,key:.cMajor) == 2, "Sol4 is on the second line of a treble staff")
check(SongClef.bass.stepsAboveBottom(64,key:.cMajor) == 12, "Mi4 correctly needs ledger lines above a bass staff")
check(SongClef.bass.stepsAboveBottom(43,key:.gMajor) == 0, "Sol2 remains on the bass bottom line")
let clefJSON = Data("""
{"version":2,"title":"Mi4 left then sol4 right","staffLayout":"grand","leftHandClef":"treble","keySignature":"C major","beatsPerBar":4,"measures":[{"notes":[{"pitch":"E4","hand":"left","beats":1},{"pitch":"G4","hand":"right","beats":1},{"pitch":"G4","hand":"right","beats":2}]}]}
""".utf8)
let clefSong = try! SongFile.decode(clefJSON).song
check(clefSong.effectiveLeftClef == .treble && clefSong.playback.map(\.midi) == [64,67,67], "Import preserves the lower treble clef and exact screenshot pitches")
var clefDraft = SongDraft(song:clefSong); clefDraft.leftHandClef = .bass
check(clefDraft.song().playback == clefSong.playback && clefDraft.song().effectiveLeftClef == .bass, "Switching clef does not change note pitches, hand assignments, or timing")
check(MelodyPlan(song:clefDraft.song(),selection:nil,bpm:60).events.map(\.midi) == MelodyPlan(song:clefSong,selection:nil,bpm:60).events.map(\.midi), "Clef choice does not transpose playback")
check(try! SongFile.decode(SongFile.encode(clefSong)).song.effectiveLeftClef == .treble, "Lower clef survives JSON roundtrip")
check(SongDraft().effectiveLeftClef == .treble, "New beginner songs start with matching treble clefs")
check(completeChristmas.effectiveLeftClef == .bass && grandImport.effectiveLeftClef == .bass, "Existing piano scores and imports without clef keep bass notation")
let clefDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("PianoClefTests-\(UUID().uuidString)")
let clefStore = SongLibraryStore(url:clefDirectory.appendingPathComponent("songs.json"))
do {
 try clefStore.save([clefSong,grandImport])
 let restored = try clefStore.load()!
 check(restored[0].effectiveLeftClef == .treble && restored[1].effectiveLeftClef == .bass, "Local storage restores chosen clefs and older implicit bass defaults")
 try FileManager.default.removeItem(at:clefDirectory)
} catch { check(false,"Clef save/load failed: \(error)") }
let badClefJSON = Data(String(data:clefJSON,encoding:.utf8)!.replacingOccurrences(of:"\"leftHandClef\":\"treble\"",with:"\"leftHandClef\":\"alto\"").utf8)
check((try? SongFile.decode(badClefJSON)) == nil, "Unsupported lower clefs are rejected explicitly")

// Polyphonic microphone fixtures use independently decaying piano harmonics,
// unequal hand volumes, and slight detuning. They are not real-piano recordings.
func pianoMix(_ tones: [(Int,Double,Double)],rate: Double = 48000,harmonics: [Double] = [1,0.35,0.14,0.06,0.035,0.02],frames: Int = PianoChord.windowSize) -> [Float] {
 var result = [Float](repeating:0,count:frames)
 for (midi,amplitude,cents) in tones {
  let frequency = 440*pow(2,(Double(midi-69)+cents/100)/12)
  for frame in result.indices {
   let t = Double(frame)/rate
   var sample = 0.0
   for (index,strength) in harmonics.enumerated() {
    sample += strength*sin(2*Double.pi*frequency*Double(index+1)*t+Double(index)*0.17)
   }
   result[frame] += Float(amplitude*sample*exp(-1.5*t))
  }
 }
 return result
}
for rate in [44100.0,48000.0] {
 for tones: [(Int,Double,Double)] in [[(43,0.18,0),(67,0.12,0)],[(48,0.18,0),(64,0.08,0)],[(60,0.10,0),(64,0.10,0),(67,0.10,0)],[(64,0.14,0),(65,0.12,0)],[(57,0.14,0),(69,0.12,0)],[(43,0.18,0),(67,0.035,0)],[(48,0.1,-20),(64,0.1,22)]] {
  let pitches = PianoChord.detect(pianoMix(tones,rate:rate),rate:rate)
  let expected = Set(tones.map { $0.0 })
  check(pitches == expected,"Piano chord \(expected.sorted()) at \(rate), heard \(pitches.sorted())")
 }
 for midi in [21,24,36,43,48,60,67,81,96,108] {
  let heard = PianoChord.detect(pianoMix([(midi,0.18,0)],rate:rate),rate:rate)
  check(heard == [midi],"Single piano MIDI \(midi) does not invent a chord: \(heard.sorted())")
 }
}
check(PianoChord.detect([],rate:48000).isEmpty && PianoChord.detect([Float](repeating:0,count:8192),rate:48000).isEmpty,"Polyphonic silence and short buffers reject notes")
var chordNoiseState: UInt64 = 1234567
let chordNoise: [Float] = (0..<8192).map { _ in chordNoiseState = chordNoiseState &* 6364136223846793005 &+ 1; return Float(Double(chordNoiseState>>32)/Double(UInt32.max)-0.5)*0.06 }
check(PianoChord.detect(chordNoise,rate:48000).isEmpty,"Broadband noise does not satisfy chord targets")
let calibratedChord = PianoChord.detect(pianoMix([(48,0.15,65),(64,0.12,-60)]),rate:48000,tuning:[48:440*pow(2,(Double(48-69)+0.65)/12),64:440*pow(2,(Double(64-69)-0.60)/12)])
check(calibratedChord == [48,64],"Chord detection uses calibrated key frequencies")
var concurrent = SongPractice(notes:twoHands.playback); concurrent.start()
concurrent.hearPitches([48,64],quiet:false)
check(concurrent.position == 0,"One mixed frame is not enough")
concurrent.hearPitches([48,64],quiet:false)
check(concurrent.position == 1,"Two stable mixed frames accept both required notes in one step")
var rolled = SongPractice(notes:twoHands.playback); rolled.start()
for _ in 0..<2 { rolled.hearPitches([48],quiet:false) }
check(rolled.position == 0 && rolled.acceptedPitches == [48],"Earlier hand is retained while waiting for quieter/later hand")
rolled.hearPitches([48,64],quiet:false)
rolled.hearPitches([64],quiet:false)
check(rolled.position == 1,"A slightly rolled chord advances after both keys are confirmed")
var wrongChord = SongPractice(notes:twoHands.playback); wrongChord.start()
for _ in 0..<3 { wrongChord.hearPitches([48,65],quiet:false) }
check(wrongChord.position == 0 && wrongChord.wrongMidi == 65,"Adjacent wrong key does not replace the required chord pitch")
let repeatChordNotes = [twoHands.playback[0],twoHands.playback[0]]
var heldChord = SongPractice(notes:repeatChordNotes); heldChord.start()
for _ in 0..<8 { heldChord.hearPitches([48,64],quiet:false) }
check(heldChord.position == 1,"Holding a chord does not pass its repeated occurrence")
heldChord.hearPitches([48,64],quiet:false,attack:true); heldChord.hearPitches([48,64],quiet:false)
check(heldChord.status == .finished,"Fresh attack rearms a repeated chord")
var releasedChord = SongPractice(notes:repeatChordNotes); releasedChord.start()
for _ in 0..<2 { releasedChord.hearPitches([48,64],quiet:false) }
for _ in 0..<2 { releasedChord.hearPitches([],quiet:false) }
for _ in 0..<2 { releasedChord.hearPitches([48,64],quiet:false) }
check(releasedChord.status == .finished,"Per-key disappearance rearms a repeated chord without total room silence")
var chordColors = ChordKeyFeedback()
chordColors.observe([48,64],expected:[48,64],quiet:false,attack:false)
chordColors.observe([48,64],expected:[55],quiet:false,attack:false)
check(chordColors.pitches == [48,64] && chordColors.correct == [48,64],"Both accepted keys stay green across cursor advance")
chordColors.observe([48,65],expected:[48,64],quiet:false,attack:true)
check(chordColors.correct == [48] && chordColors.pitches == [48,65],"Mixed keyboard feedback colors correct and wrong pitches independently")

let earlyHand = pianoMix([(48,0.16,0)],frames:16000)
let lateHand = pianoMix([(64,0.07,0)],frames:16000)
let staggeredHands = earlyHand.indices.map { index in earlyHand[index]+(index >= 2400 ? lateHand[index-2400] : 0) }
var staggeredPractice = SongPractice(notes:twoHands.playback); staggeredPractice.start(selection:0...0)
for end in stride(from:8192,through:12288,by:1024) {
 let detected = PianoChord.detect(Array(staggeredHands[(end-8192)..<end]),rate:48000)
 staggeredPractice.hearPitches(detected,quiet:false)
}
check(staggeredPractice.status == .finished,"A softer hand arriving 50 ms late completes the chord through real overlapping analysis windows")
let synthesizedChord = MelodyPlan(song:twoHands,selection:0...0,bpm:60).samples(rate:48000)
let synthesizedDetected = PianoChord.detect(Array(synthesizedChord.prefix(PianoChord.windowSize)),rate:48000)
check(synthesizedDetected == [48,64], "Actual app synthesizer chord is detected end to end: \(synthesizedDetected.sorted())")
if CommandLine.arguments.contains("--benchmark-chords") {
 let fixture = pianoMix([(43,0.18,0),(67,0.08,0)])
 let started = Date.timeIntervalSinceReferenceDate
 for _ in 0..<20 { let heard = PianoChord.detect(fixture,rate:48000); if heard.isEmpty { _ = Pitch.detect(Array(fixture.suffix(4096)),rate:48000) } }
 print("Song piano analysis average: \((Date.timeIntervalSinceReferenceDate-started)*1000/20) ms")
}
var practiceOnlyLesson = SongLesson()
practiceOnlyLesson.start(mode:.practiceOnly)
check(practiceOnlyLesson.phase == .waitingForInput && practiceOnlyLesson.completedRounds == 0, "Practice-only starts microphone readiness without a demonstration")
check(!practiceOnlyLesson.demonstrationFinished(), "A stale demo callback cannot enter practice-only input")
practiceOnlyLesson.microphoneStarted()
check(practiceOnlyLesson.phase == .yourTurn, "Practice-only enters the student's turn directly")
let loopNotes = [SheetNote(id:0,midi:60,beats:1,syllable:""),SheetNote(id:1,midi:62,beats:1,syllable:""),SheetNote(id:2,midi:64,beats:1,syllable:""),SheetNote(id:3,midi:65,beats:1,syllable:"")]
var listeningLoop = SongPractice(notes:loopNotes)
listeningLoop.start(selection:1...2,repeatPassage:true)
for midi in [62,64] { for _ in 0..<Recognition.matchingFrames { listeningLoop.hearPitches([midi],quiet:false) } }
check(listeningLoop.position == 1 && listeningLoop.completedLoops == 1 && listeningLoop.status == .playing, "Practice-only returns to the selected first note, not the song's first note")
check(!practiceOnlyLesson.partCompleted() && practiceOnlyLesson.phase == .yourTurn && practiceOnlyLesson.completedRounds == 1, "A completed silent round keeps listening and never requests playback")
for _ in 0..<Recognition.matchingFrames { listeningLoop.hearPitches([65],quiet:false) }
check(listeningLoop.position == 1 && listeningLoop.completedLoops == 1, "A note beyond the selected end cannot extend the loop")
listeningLoop.pause(); practiceOnlyLesson.pause()
practiceOnlyLesson.microphoneStarted()
check(practiceOnlyLesson.phase == .paused && listeningLoop.status == .paused, "Pause blocks late input callbacks in practice-only mode")
practiceOnlyLesson.resume(); listeningLoop.resume()
check(practiceOnlyLesson.phase == .waitingForInput && listeningLoop.position == 1 && practiceOnlyLesson.completedRounds == 1, "Resume preserves practice-only position and rounds without a demo")
practiceOnlyLesson.microphoneStarted()
var singleChordLoop = SongPractice(notes:twoHands.playback)
singleChordLoop.start(selection:0...0,repeatPassage:true)
for _ in 0..<10 { singleChordLoop.hearPitches([48,64],quiet:false) }
check(singleChordLoop.completedLoops == 1 && singleChordLoop.position == 0, "One-note/chord practice-only loop does not race through held keys")
singleChordLoop.hearPitches([48,64],quiet:false,attack:true); singleChordLoop.hearPitches([48,64],quiet:false)
check(singleChordLoop.completedLoops == 2, "Fresh strike completes another single-chord loop")
practiceOnlyLesson.start(mode:.listenAndPlay)
check(practiceOnlyLesson.phase == .demonstration && practiceOnlyLesson.completedRounds == 0, "Switching back to Listen & play restores demonstration-first behavior")

check(SongPracticeMode.allCases == [.listenAndPlay,.practiceOnly,.followSheet], "Song modes include pitch-independent sheet following")
var review = SongPractice(notes:loopNotes)
review.start(selection:1...2,advanceOnAttempt:true)
review.hear(nil,quiet:true,tuning:[:]); review.hear(nil,quiet:false,tuning:[:])
check(review.position == 1 && review.results.isEmpty, "Silence and unrecognized sound are not attempts")
let nearWrongHz = 440*pow(2,Double(63-69)/12)
review.hear(nearWrongHz,quiet:false,tuning:[:])
check(review.position == 1 && review.results.isEmpty, "Review waits for stable recognition, not a single noisy observation")
review.hear(nearWrongHz,quiet:false,tuning:[:])
check(review.position == 2 && review.results[1]?[62] == SongPitchAttempt(expected:62,heard:63) && review.stepGrades[1] == false, "Wrong attempt is recorded red at its original position and advances")
for _ in 0..<8 { review.hear(nearWrongHz,quiet:false,tuning:[:]) }
check(review.position == 2 && review.answeredCount == 1, "Held wrong note cannot run through the next notes")
for _ in 0..<2 { review.hear(440*pow(2,Double(64-69)/12),quiet:false,tuning:[:]) }
check(review.status == .finished && review.correctCount == 1 && review.expectedCount == 2 && !review.allGreen, "Mixed round finishes after the selected end without waiting for correction")
check(review.results[1]?[62]?.heard == 63 && review.stepGrades[2] == true, "Earlier red and later green attempts remain in the finished round")
var reviewLesson = SongLesson(); reviewLesson.start(); reviewLesson.demonstrationFinished(); reviewLesson.microphoneStarted()
check(reviewLesson.partCompleted() && reviewLesson.phase == .demonstration && reviewLesson.completedRounds == 1 && !review.results.isEmpty, "An imperfect round returns to the demo while its review remains available")
review.start(selection:1...2,advanceOnAttempt:true)
check(review.results.isEmpty && review.answeredCount == 0, "The next student turn starts with a fresh review")
for midi in [62,64] { for _ in 0..<2 { review.hearPitches([midi],quiet:false) } }
check(review.status == .finished && review.allGreen && review.correctCount == 2, "A clean repeat yields all green notes")
var chordReview = SongPractice(notes:twoHands.playback)
chordReview.start(selection:0...0,advanceOnAttempt:true)
for _ in 0..<2 { chordReview.hearPitches([48,65],quiet:false) }
check(chordReview.status == .finished && chordReview.correctCount == 1 && chordReview.expectedCount == 2 && chordReview.stepGrades[0] == false, "Correct left and wrong right complete one chord with separate green/red results")
check(chordReview.results[0]?[48]?.correct == true && chordReview.results[0]?[64]?.heard == 65, "Wrong chord pitch is assigned to the remaining expected hand")
var rolledReview = SongPractice(notes:twoHands.playback)
rolledReview.start(selection:0...0,advanceOnAttempt:true)
for _ in 0..<2 { rolledReview.hearPitches([63],quiet:false) }
check(rolledReview.position == 0 && rolledReview.answeredCount == 1 && rolledReview.stepGrades.isEmpty, "A wrong rolled hand is recorded without requiring a correction")
for _ in 0..<2 { rolledReview.hearPitches([48],quiet:false) }
check(rolledReview.status == .finished && rolledReview.results[0]?[64]?.heard == 63, "The other hand completes the rolled chord without erasing its mistake")
var allWrongReview = SongPractice(notes:loopNotes)
allWrongReview.start(advanceOnAttempt:true)
for midi in [61,63,66,67] { for _ in 0..<2 { allWrongReview.hearPitches([midi],quiet:false) } }
check(allWrongReview.status == .finished && allWrongReview.correctCount == 0 && allWrongReview.answeredCount == 4, "A whole incorrect performance can still finish for review")
var heldReview = SongPractice(notes:[target,repeated])
heldReview.start(advanceOnAttempt:true)
for _ in 0..<8 { heldReview.hearPitches([61],quiet:false) }
check(heldReview.position == 1 && heldReview.answeredCount == 1, "One held wrong pitch is one attempt, even across repeated targets")
heldReview.hearPitches([],quiet:true)
for _ in 0..<2 { heldReview.hearPitches([61],quiet:false) }
check(heldReview.status == .finished && heldReview.answeredCount == 2, "A released and replayed wrong pitch can answer the next target")
check(SongAttemptReview.grade(chordReview.results,steps:0...0,midi:48) == true && SongAttemptReview.grade(chordReview.results,steps:0...0,midi:64) == false && SongAttemptReview.grade(chordReview.results,steps:0...0,midi:72) == nil, "Notation distinguishes green, red, and unattempted pitches")
var pausedReview = SongPractice(notes:loopNotes); pausedReview.start(advanceOnAttempt:true)
let pausedNearHz = 440*pow(2,Double(62-69)/12)
pausedReview.hear(pausedNearHz,quiet:false,tuning:[:]); pausedReview.pause(); pausedReview.resume()
for _ in 0..<3 { pausedReview.hear(pausedNearHz,quiet:false,tuning:[:]) }
check(pausedReview.answeredCount == 0, "Resuming does not accept a wrong key held through Pause")

check(SongMistakePolicy.relevant([36,58,59,60,61,62,63,72],expected:[60]) == [58,59,60,61,62], "Mistake neighborhood includes only two semitones either side, with octave intact")
for heard in [21,48,57,63,72,108] {
 var filtered = SongPractice(notes:[target]); filtered.start(advanceOnAttempt:true)
 for _ in 0..<4 { filtered.hearPitches([heard],quiet:false,attack:true) }
 check(filtered.results.isEmpty && filtered.position == 0, "Distant polyphonic pitch \(heard) does not score or advance")
 for _ in 0..<4 { filtered.hear(440*pow(2,Double(heard-69)/12),quiet:false,tuning:[:],attack:true) }
 check(filtered.results.isEmpty && filtered.position == 0, "Distant monophonic pitch \(heard) does not score or advance")
}
for heard in [58,59,61,62] {
 var neighbor = SongPractice(notes:[target]); neighbor.start(advanceOnAttempt:true)
 for _ in 0..<2 { neighbor.hearPitches([heard],quiet:false) }
 check(neighbor.status == .finished && neighbor.results[0]?[60]?.heard == heard && neighbor.correctCount == 0, "Nearby key \(heard) remains a red advancing attempt")
}
var filteredChord = SongPractice(notes:twoHands.playback)
filteredChord.start(selection:0...0,advanceOnAttempt:true)
for _ in 0..<2 { filteredChord.hearPitches([48,84],quiet:false) }
check(filteredChord.position == 0 && filteredChord.answeredCount == 1 && filteredChord.results[0]?[48]?.correct == true, "Correct bass plus distant noise does not consume the right-hand answer")
for _ in 0..<2 { filteredChord.hearPitches([49,84],quiet:false) }
check(filteredChord.answeredCount == 1, "A pitch near an already-answered bass key cannot be assigned to the remaining treble key")
for _ in 0..<2 { filteredChord.hearPitches([65,84],quiet:false) }
check(filteredChord.status == .finished && filteredChord.results[0]?[64]?.heard == 65 && filteredChord.answeredCount == 2, "Nearby treble error is graded independently while distant noise stays ignored")
var cleanNoiseChord = SongPractice(notes:twoHands.playback)
cleanNoiseChord.start(selection:0...0,advanceOnAttempt:true)
for _ in 0..<2 { cleanNoiseChord.hearPitches([21,48,64,108],quiet:false) }
check(cleanNoiseChord.allGreen, "Both correct hands remain green with unrelated pitches present")
var heldNoise = SongPractice(notes:[target,repeated]); heldNoise.start(advanceOnAttempt:true)
for _ in 0..<2 { heldNoise.hearPitches([60],quiet:false) }
for _ in 0..<4 { heldNoise.hearPitches([84],quiet:false,attack:true) }
for _ in 0..<4 { heldNoise.hearPitches([60],quiet:false) }
check(heldNoise.position == 1 && heldNoise.answeredCount == 1, "Ignored distant noise cannot rearm a held repeated key")
var practiceNoise = SongPractice(notes:[target]); practiceNoise.start()
for _ in 0..<3 { practiceNoise.hearPitches([84],quiet:false) }
check(practiceNoise.wrongMidi == nil && practiceNoise.position == 0, "Practice-only mode also suppresses distant error feedback")
for _ in 0..<2 { practiceNoise.hearPitches([61],quiet:false) }
check(practiceNoise.wrongMidi == 61 && practiceNoise.position == 0, "Practice-only still shows nearby wrong keys without advancing")
check(practiceNoise.relevantPitches([36,60,61,84]) == [60,61], "Keyboard feedback uses the same mistake neighborhood")

var interruptedNear = SongPractice(notes:[target]); interruptedNear.start(advanceOnAttempt:true)
let nearCSharp = 440*pow(2,Double(61-69)/12)
interruptedNear.hear(nearCSharp,quiet:false,tuning:[:])
interruptedNear.hearPitches([84],quiet:false)
interruptedNear.hear(nearCSharp,quiet:false,tuning:[:])
check(interruptedNear.results.isEmpty, "Distant spectral noise clears stale monophonic confirmation without creating an attempt")
var interruptedSpectrum = SongPractice(notes:[target]); interruptedSpectrum.start(advanceOnAttempt:true)
interruptedSpectrum.hearPitches([61],quiet:false)
interruptedSpectrum.hear(440*pow(2,Double(84-69)/12),quiet:false,tuning:[:])
interruptedSpectrum.hearPitches([61],quiet:false)
check(interruptedSpectrum.results.isEmpty, "Distant monophonic noise clears stale spectral confirmation")
if let flag = CommandLine.arguments.firstIndex(of:"--write-example"), CommandLine.arguments.indices.contains(flag+1) {
 try! SongFile.encode(.christmas).write(to:URL(fileURLWithPath:CommandLine.arguments[flag+1]))
}
for path in CommandLine.arguments.dropFirst() where path.hasSuffix(".json") {
 do { let imported = try SongFile.decode(Data(contentsOf:URL(fileURLWithPath:path))); check(!imported.song.playback.isEmpty, "Example import: \(path)") }
 catch { check(false, "Example import failed: \(error)") }
}
do {
 let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
 defer { try? FileManager.default.removeItem(at:folder) }
 let store = CalibrationStore(url:folder.appendingPathComponent("calibration.json"))
 check(try store.load() == nil,"Absent calibration uses standard tuning")
 let saved = CalibrationStore.Snapshot(low:21,high:108,tuning:[60:263.2,69:441])
 try store.save(saved)
 check(try CalibrationStore(url:store.url).load() == saved,"Calibration and keyboard range survive reopening")
 do { try store.save(.init(low:48,high:84,tuning:[60:440])); check(false,"Reject wrong-key calibration") } catch {}
 check(try store.load() == saved,"Invalid tuning does not overwrite calibration")
 try store.save(.init(low:48,high:84,tuning:[:]))
 check(try store.load()?.tuning.isEmpty == true,"Reset restores standard tuning")
 try Data("broken".utf8).write(to:store.url)
 do { _ = try store.load(); check(false,"Report damaged calibration") } catch {}
 check(try String(contentsOf:store.url,encoding:.utf8) == "broken","Preserve damaged archive")
} catch { check(false,"Calibration persistence: \(error)") }


var gradedLoop = SongPractice(notes:loopNotes)
gradedLoop.start(selection:1...2,repeatPassage:true,advanceOnAttempt:true)
for _ in 0..<4 { gradedLoop.hearPitches([90],quiet:false) }
check(gradedLoop.position == 1 && gradedLoop.results.isEmpty, "Practice loop ignores distant noise")
for _ in 0..<2 { gradedLoop.hearPitches([63],quiet:false) }
check(gradedLoop.position == 2 && gradedLoop.stepGrades[1] == false, "Practice loop advances a nearby wrong attempt and marks it red")
for _ in 0..<6 { gradedLoop.hearPitches([63],quiet:false) }
check(gradedLoop.position == 2, "Held wrong attempt cannot advance practice again")
for _ in 0..<2 { gradedLoop.hearPitches([64],quiet:false) }
check(gradedLoop.completedLoops == 1 && gradedLoop.position == 1 && gradedLoop.status == .playing && gradedLoop.results.isEmpty, "Imperfect practice loops to selected start with fresh grades")

var sheetDetector = SheetFollowDetector()
check(!sheetDetector.observe(pitches:[90],quiet:false,attack:true,time:0), "Sheet following ignores a single unstable frame")
check(sheetDetector.observe(pitches:[90],quiet:false,attack:false,time:0.03), "Any stable pitch counts, even far from the score")
for i in 1...20 { check(!sheetDetector.observe(pitches:[90],quiet:false,attack:false,time:0.03+Double(i)*0.03), "Sustained note cannot run through sheet") }
sheetDetector.reset()
_ = sheetDetector.observe(pitches:[90],quiet:false,attack:true,time:0.60)
_ = sheetDetector.observe(pitches:[90],quiet:false,attack:false,time:0.63)
check(!sheetDetector.observe(pitches:[48,90],quiet:false,attack:true,time:0.68), "Rolled chord starts within the same strike")
check(!sheetDetector.observe(pitches:[48,90],quiet:false,attack:false,time:0.9), "Rolled chord does not become an extra step after cooldown")
check(sheetDetector.observe(pitches:[48,90],quiet:false,attack:true,time:1.0), "Fresh strike of the same chord advances once")
_ = sheetDetector.observe(pitches:[],quiet:true,attack:false,time:1.1)
_ = sheetDetector.observe(pitches:[60],quiet:false,attack:false,time:1.3)
check(sheetDetector.observe(pitches:[60],quiet:false,attack:false,time:1.33), "A released and replayed key advances")
sheetDetector.reset(requireRelease:true)
for i in 0..<4 { check(!sheetDetector.observe(pitches:[60],quiet:false,attack:false,time:2+Double(i)*0.03), "Resume does not count a held note") }
var sheetPractice = SongPractice(notes:twoHands.playback)
sheetPractice.start(selection:0...0,repeatPassage:true)
check(sheetPractice.followStrike() && sheetPractice.completedLoops == 1 && sheetPractice.results.isEmpty, "One chord strike follows the whole step without grading")
sheetPractice.pause()
check(!sheetPractice.followStrike(), "Paused sheet ignores strikes")
let sheetRows = SongSheetRows.make(notes:loopNotes,measureEnds:[],width:310)
check(sheetRows.flatMap { Array($0) } == Array(loopNotes.indices), "Wrapped sheet includes every step exactly once")
check(SongSheetRows.make(notes:[],measureEnds:[],width:0).isEmpty, "Empty sheet has no systems")
var followLesson = SongLesson(); followLesson.start(mode:.followSheet)
check(followLesson.phase == .waitingForInput, "Follow sheet begins directly with microphone input")
followLesson.microphoneStarted()
check(!followLesson.partCompleted() && followLesson.phase == .yourTurn, "Follow sheet loops without a demonstration")
var tappedSheet = SongPractice(notes:loopNotes)
check(tappedSheet.restartFollowing(at:2,selection:1...2) && tappedSheet.position == 2 && tappedSheet.range == 2..<3, "Tapped note becomes practice and loop start while keeping the selected end")
check(tappedSheet.followStrike() && tappedSheet.completedLoops == 1 && tappedSheet.position == 2 && tappedSheet.results.isEmpty, "Following loops from tapped note without grades")
check(tappedSheet.restartFollowing(at:1,selection:1...2) && tappedSheet.position == 1 && tappedSheet.completedLoops == 0, "Tap can go back before the previous restart point and resets progress")
check(!tappedSheet.restartFollowing(at:0,selection:1...2) && tappedSheet.position == 1, "Tap outside marked passage does not change practice")
tappedSheet.pause()
check(tappedSheet.restartFollowing(at:2,selection:1...2) && tappedSheet.status == .playing, "A paused practice can be repositioned for resume")
if failures > 0 { exit(1) }
print("Passed pitch, chord, score, practice, persistence, and full-sheet following checks")
