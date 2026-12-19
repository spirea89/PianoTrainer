import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

@MainActor final class SongAudioPlayer: ObservableObject {
 @Published private(set) var isPlaying = false
 @Published private(set) var isPreparing = false
 @Published private(set) var position: Int?
 @Published private(set) var pressedMIDIs: Set<Int> = []
 @Published private(set) var strikeSerial = 0
 @Published private(set) var error: String?
 @Published private(set) var interruptionSerial = 0
 private var engine: AVAudioEngine?
 private var node: AVAudioPlayerNode?
 private var render: Task<[Float],Never>?
 private var clock: Task<Void,Never>?
 private var generation = UUID()
 private var interruption: NSObjectProtocol?
 init() {
  interruption = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification,object:nil,queue:.main) { [weak self] _ in
   Task { @MainActor in self?.stop(); self?.interruptionSerial += 1 }
  }
 }
 deinit { if let interruption { NotificationCenter.default.removeObserver(interruption) } }
 func play(song: PracticeSong, selection: ClosedRange<Int>?, bpm: Double, repeats: Bool, articulation: PlaybackArticulation = .nonLegato,hands: SongHands = .both,onFinished: (@MainActor () -> Void)? = nil) async {
  stop(); error = nil
  let id = generation, rate = 44100.0
  let plan = MelodyPlan(song:song,selection:selection,bpm:bpm,articulation:articulation,hands:hands)
  guard plan.duration > 0 else { return }
  guard plan.duration <= 384, plan.events.count <= 8192 else { error = "This passage is too long to preview. Mark a shorter part (up to 256 beats at 40 BPM)."; return }
  isPreparing = true
  let task = Task.detached(priority:.userInitiated) { plan.samples(rate:rate) }
  render = task
  let samples = await task.value
  guard generation == id else { return }
  render = nil
  do {
   let session = AVAudioSession.sharedInstance()
   try session.setCategory(.playback,mode:.default)
   try session.setActive(true)
   let format = AVAudioFormat(standardFormatWithSampleRate:rate,channels:1)!
   guard !samples.isEmpty, let buffer = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(samples.count)) else { throw PlaybackError.empty }
   buffer.frameLength = AVAudioFrameCount(samples.count)
   samples.withUnsafeBufferPointer { source in buffer.floatChannelData![0].update(from:source.baseAddress!,count:samples.count) }
   let engine = AVAudioEngine(), node = AVAudioPlayerNode()
   self.engine = engine; self.node = node
   engine.attach(node); engine.connect(node,to:engine.mainMixerNode,format:format)
   #if DEBUG
   if CommandLine.arguments.contains("--verify-song-playback") || CommandLine.arguments.contains("--verify-song-lesson") { node.volume = 0 }
   #endif
   node.scheduleBuffer(buffer,at:nil,options:repeats ? .loops : [],completionCallbackType:.dataPlayedBack) { [weak self] _ in
    Task { @MainActor in guard let self, self.generation == id else { return }; self.stop(); onFinished?() }
   }
   try engine.start(); node.play()
   isPreparing = false; isPlaying = true
   position = SongPassage.range(selection,count:song.playback.count).lowerBound
   pressedMIDIs = plan.pressedKeys(at:0)
   strikeSerial += 1
   clock = Task { [weak self] in
    var lastCycle = 0
    while !Task.isCancelled {
     guard let self, self.generation == id else { return }
     if let time = node.lastRenderTime, let playerTime = node.playerTime(forNodeTime:time) {
      let seconds = Double(max(0,playerTime.sampleTime)) / playerTime.sampleRate
      let cursor = repeats ? seconds.truncatingRemainder(dividingBy:plan.duration) : seconds
      let cycle = repeats ? Int(seconds/plan.duration) : 0
      if let note = plan.position(at:cursor), self.position != note || cycle != lastCycle {
       self.position = note
       if cycle != lastCycle || !plan.isTiedContinuation(at:note) { self.strikeSerial += 1 }
      }
      lastCycle = cycle
      let pressed = plan.pressedKeys(at:cursor)
      if self.pressedMIDIs != pressed { self.pressedMIDIs = pressed }
     }
     do { try await Task.sleep(for:.milliseconds(30)) } catch { return }
    }
   }
  } catch { stop(); self.error = "Could not play the melody: \(error.localizedDescription)" }
 }
 func stop() {
  generation = UUID(); render?.cancel(); render = nil; clock?.cancel(); clock = nil
  let wasActive = engine != nil
  node?.stop(); engine?.stop(); node = nil; engine = nil
  isPlaying = false; isPreparing = false; position = nil; pressedMIDIs = []; error = nil
  if wasActive { try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation) }
 }
 private enum PlaybackError: Error { case empty }
}

struct SongsView: View {
 @Environment(\.pianoTheme) private var theme
 @EnvironmentObject var session: Session
 @EnvironmentObject var audio: Listener
 @Environment(\.scenePhase) private var scenePhase
 @StateObject private var player = SongAudioPlayer()
 @State private var library: [PracticeSong] = [.christmas]
 @State private var songIndex = 0
 @State private var libraryLoaded = false
 @State private var libraryError: String?
 @State private var loadFailed = false
 @State private var confirmingDelete = false
 @State private var hands: SongHands = .both
 @State private var editorDraft: SongDraft?
 @State private var editingIndex: Int?
 @State private var importRoute: SongImportRoute?
 @State private var showFileImport = false
 @State private var pendingImport: ImportedSong?
 @State private var importError: String?
 @State private var importing = false
 @State private var importGeneration = UUID()
 private var song: PracticeSong { library.indices.contains(songIndex) ? library[songIndex] : .christmas }
 @State private var practice = SongPractice(notes: PracticeSong.christmas.playback)
 @State private var lesson = SongLesson()
 @State private var practiceMode: SongPracticeMode = .listenAndPlay
 @State private var lessonError: String?
 @State private var followDetector = SheetFollowDetector()
 @State private var feedback = PracticeKeyFeedback()
 @State private var chordFeedback = ChordKeyFeedback()
 @State private var heardRange: Set<Int> = []
 @State private var selection: ClosedRange<Int>?
 @State private var marking = false
 @State private var firstMark: Int?
 @State private var selectionBeforeMark: ClosedRange<Int>?
 @State private var repeats = false
 @State private var bpm = 90.0
 @State private var articulation: PlaybackArticulation = .legato
 @State private var followRequest = UUID()
 @State private var markerMessage: String?
 @State private var requestingAudio = false
 @State private var operation = UUID()
 @State private var visible = false
 private var range: Range<Int> { SongPassage.range(selection,count:song.playback.count) }
 private var hearing: Bool { player.isPlaying || player.isPreparing }
 private var cursor: Int { player.position ?? (lesson.phase == .demonstration ? range.lowerBound : practice.position) }
 private var keyboardKeys: Set<Int> {
  #if DEBUG
  if CommandLine.arguments.contains("--preview-song-keyboard") { return [66] }
  if CommandLine.arguments.contains("--preview-practice-keyboard"), let note = feedback.note { return [note.midi] }
  #endif
  if player.isPlaying { return player.pressedMIDIs }
  if lesson.phase == .yourTurn, audio.listening {
   if audio.pitches != nil { return chordFeedback.pitches }
   if let note = feedback.note { return [note.midi] }
  }
  return []
 }
 var body: some View {
  NavigationStack {
   ScrollViewReader { page in
   ScrollView {
    VStack(alignment: .leading, spacing: 16) {
     if library.count > 1 {
      Picker("Song",selection:Binding(get:{songIndex},set:{ value in
       guard library.indices.contains(value) else { return }
       pauseLesson(); songIndex = value; resetSongSelection()
      })) {
       ForEach(library.indices,id: \.self) { Text(library[$0].title).tag($0) }
      }.pickerStyle(.menu)
     }
     PianoPageHeading(eyebrow:theme == .kids ? "YOUR SONGBOOK" : "THE SONGBOOK",title:song.title,subtitle:"\(song.keySignature.rawValue) · \(song.beatsPerBar)/4 · Saved on this iPhone",compact:true)
     SongHandLegend()
     Picker("Hands to practice and hear",selection:$hands) {
      ForEach(SongHands.allCases,id: \.self) { Text($0.rawValue).tag($0) }
     }.pickerStyle(.segmented)
     SongPracticeModePicker(selection:$practiceMode).disabled(marking || requestingAudio)
     if let libraryError {
      Text(libraryError).font(.callout).foregroundStyle(.red)
      if loadFailed { Button("Retry loading saved songs") { loadLibrary() } }
     }
     HStack {
      Button("Edit song",systemImage:"pencil") { openEditor(new:false) }
      Button("New song",systemImage:"plus") { openEditor(new:true) }
     }.buttonStyle(.bordered)
     if importing { ProgressView("Reading song file…") }
     if lesson.phase == .demonstration {
      Label("App’s turn — listen",systemImage:"speaker.wave.2.fill").font(.headline).foregroundStyle(theme.accent)
     } else if lesson.phase == .yourTurn {
      Label("Your turn — play",systemImage:"mic.fill").font(.headline).foregroundStyle(.green)
     } else if lesson.phase == .waitingForInput {
      Label("Get ready — your turn is next",systemImage:"hourglass").font(.callout).foregroundStyle(.secondary)
     } else if lesson.phase == .paused {
      Label("Practice paused",systemImage:"pause.fill").font(.callout).foregroundStyle(.secondary)
     }
     HStack {
      Text(marking ? (firstMark == nil ? "Place start cut" : "Place end cut") : (selection == nil ? "Full song" : "Notes \(range.lowerBound+1)–\(range.upperBound)")).font(.headline)
      Spacer()
      Button(marking ? "Cancel marking" : "Mark passage",systemImage:"crop") {
       if marking { selection = selectionBeforeMark; marking = false }
       else { selectionBeforeMark = selection; selection = nil; marking = true }
       firstMark = nil; markerMessage = nil; stopAndReset()
       if !marking { followRequest = UUID() }
      }.buttonStyle(.bordered)
     }
     if selection != nil {
      Button("Use full song",systemImage:"arrow.up.left.and.arrow.down.right") {
       selection = nil; selectionBeforeMark = nil; marking = false; firstMark = nil; markerMessage = nil; stopAndReset(); followRequest = UUID()
      }.font(.callout)
     }
     if marking {
      Text(firstMark == nil ? "Tap where your passage starts. Only the start line will appear." : "Start is set. Tap the last note to place the End line.")
       .font(.callout).foregroundStyle(theme.accent)
     }
     if let markerMessage { Text(markerMessage).font(.caption).foregroundStyle(.orange) }
     if practiceMode != .followSheet || marking {
     ContinuousSongStaff(song:song,hands:hands,results:practice.results,grades:practice.stepGrades,position:cursor,wrong:hearing ? nil : practice.wrongMidi,selection:selection,pendingStart:firstMark,marking:marking,following:hearing || practice.status == .playing,followRequest:followRequest,onMark:mark,onMoveStart:moveStart,onMoveEnd:moveEnd,onEditBegan:stopAndReset)
     }
     if !marking && practiceMode != .followSheet {
      SongPianoKeyboard(layout:SongKeyboardLayout(notes:song.playback,extraMIDIs:Array(heardRange)),pressed:keyboardKeys,
       strike:player.isPlaying ? player.strikeSerial : (lesson.phase == .yourTurn ? (audio.pitches != nil ? chordFeedback.strikeSerial : feedback.strikeSerial) : nil),
       currentMidi:player.isPlaying ? player.position.flatMap { song.playback.indices.contains($0) ? song.playback[$0].midi : nil } : feedback.note?.midi,
       correct:lesson.phase == .yourTurn ? (audio.pitches != nil ? chordFeedback.correct == chordFeedback.pitches : feedback.note?.correct) : nil,keySignature:song.keySignature,correctMIDIs:lesson.phase == .yourTurn && audio.pitches != nil ? chordFeedback.correct : nil)
     }
     HStack(spacing:12) {
      Button(hearing ? "Stop sound" : "Listen",systemImage:hearing ? "stop.fill" : "play.fill") {
       if hearing { pauseLesson() }
       else {
        stopAndReset()
        let passage = selection, tempo = bpm, looping = repeats, style = articulation, id = operation
        followRequest = UUID()
        Task { guard visible && operation == id else { return }; await player.play(song:song,selection:passage,bpm:tempo,repeats:looping,articulation:style,hands:hands) }
       }
      }.buttonStyle(.bordered).disabled(marking || requestingAudio)
      Spacer()
      if lesson.phase == .demonstration || lesson.phase == .yourTurn || lesson.phase == .waitingForInput {
       Button("Pause",systemImage:"pause.fill") { pauseLesson() }.disabled(marking)
      } else {
       Button(lesson.phase == .paused ? "Resume" : "Practice",systemImage:"mic.fill") {
        if lesson.phase == .paused { resume() } else { start() }
       }.buttonStyle(PianoPrimaryButton()).disabled(marking || requestingAudio)
      }
      if lesson.phase != .idle {
       Button("Restart",systemImage:"arrow.counterclockwise") { start() }.labelStyle(.iconOnly).disabled(marking)
      }
     }.controlSize(.large)
     HStack {
      Toggle("Loop Listen",isOn:$repeats).fixedSize().disabled(lesson.phase != .idle)
      Spacer()
      Text("Listen tempo: \(Int(bpm)) BPM").font(.caption).monospacedDigit()
     }
     Slider(value:$bpm,in:40...140,step:5).accessibilityLabel("Listening tempo")
     Picker("Playback style",selection:$articulation) {
      ForEach(PlaybackArticulation.allCases,id: \.self) { style in Text(style.rawValue).tag(style) }
     }.pickerStyle(.segmented)
     if let error = player.error ?? lessonError { Text(error).font(.callout).foregroundStyle(.red) }
     if marking {
      EmptyView()
     } else if player.isPreparing {
      ProgressView("Preparing melody…")
     } else if player.isPlaying {
      Label(lesson.phase == .demonstration ? "App’s turn — listen. Your turn starts automatically." : "Listen to the melody, then tap Practice for your turn.",systemImage:"speaker.wave.2.fill").foregroundStyle(theme.accent)
     } else if lesson.phase == .waitingForInput {
      ProgressView("Your turn — starting microphone…")
     } else if lesson.phase == .paused {
      Text("Practice paused. Tap Resume when ready.").foregroundStyle(.secondary)
     } else if practice.status == .finished {
      Label(practice.allGreen ? "All green — well played!" : "Pass complete — review the red notes",systemImage:practice.allGreen ? "star.fill" : "checkmark.circle").foregroundStyle(practice.allGreen ? Color.green : theme.accent).font(.headline)
     } else if practice.current != nil {
      HStack(alignment:.top) {
       Label("Play " + practice.remainingTones.map { "\($0.hand.short): \(Key(midi:$0.midi).practiceName(in:song.keySignature))" }.joined(separator:" + "),systemImage:"music.note").foregroundStyle(theme.accent)
       Spacer()
       if let wrong = practice.wrongMidi {
        Label("Heard \(Key(midi:wrong).practiceName(in:song.keySignature))",systemImage:"xmark.circle.fill").foregroundStyle(.red)
       }
      }.font(.headline)
     }
     if practiceMode == .followSheet && !marking {
      FullSongSheet(song:song,hands:hands,position:cursor,selection:selection,onRestart:restartFollowing).id("follow-sheet")
     }
     if !marking {
     ProgressView(value:Double(practice.notesCompleted),total:Double(max(1,practice.range.count)))
     Text("\(practice.notesCompleted) of \(practice.range.count) steps completed · Rounds: \(lesson.completedRounds)").font(.caption).monospacedDigit()
     if practiceMode == .listenAndPlay && practice.answeredCount > 0 {
      Label(practice.allGreen ? "All green — well played!" : "\(practice.correctCount) of \(practice.expectedCount) notes correct",systemImage:practice.allGreen ? "checkmark.circle.fill" : "music.note")
       .font(.headline).foregroundStyle(practice.allGreen ? Color.green : theme.accent)
      HStack(spacing:18) {
       Label("Correct",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
       Label("Try again",systemImage:"xmark.circle.fill").foregroundStyle(.red)
      }.font(.caption)
     }
     }
     PianoInfoBox(title:"Practice info & tips") {
     Text(practiceMode.instructions).font(.callout).foregroundStyle(.secondary)
     if practiceMode != .followSheet { Text("Only nearby mistakes count (within two semitones of an expected note). Distant pitches and octave errors are ignored.").font(.caption).foregroundStyle(.secondary) }
     Divider()
     ListenView(showsButton:false)
     Text("Play both hands together, or roll the keys with a small delay. Listen & play and Practice only record nearby recognized attempts and ignore unrelated pitches. Follow sheet advances on any detected note without grading. Quieter notes may need another strike. Repeated keys need release or a fresh strike.").font(.caption).foregroundStyle(.secondary)
     }
    }.padding().padding(.bottom,30)
   }
   .onChange(of:lesson.phase) { _, phase in
    if practiceMode == .followSheet && phase == .yourTurn { page.scrollTo("follow-sheet",anchor:.top) }
   }
   #if DEBUG
   .onChange(of:practiceMode) { _, mode in
    if mode == .followSheet && CommandLine.arguments.contains("--preview-follow-sheet") {
     Task { try? await Task.sleep(for:.milliseconds(200)); page.scrollTo("follow-sheet",anchor:.top) }
    }
   }
   #endif
   }.pianoScreen().navigationTitle("Songs").navigationBarTitleDisplayMode(.inline)
    .toolbar {
     ToolbarItem(placement:.topBarLeading) {
      if library.count > 1 { Button("Delete song",systemImage:"trash",role:.destructive) { confirmingDelete = true } }
     }
     ToolbarItem(placement:.topBarTrailing) {
      Menu {
       Button("From Files",systemImage:"folder") { stopAndReset(); showFileImport = true }
       Button("Paste JSON",systemImage:"doc.on.clipboard") { stopAndReset(); importRoute = .paste }
       Button("Photo with ChatGPT",systemImage:"camera") { stopAndReset(); importRoute = .photoHelp }
      } label: { Label("Import song",systemImage:"square.and.arrow.down") }
     }
    }
  }
  .onChange(of:audio.frame) { _, _ in
   guard visible && !hearing && audio.listening && lesson.phase == .yourTurn else { return }
   let previousLoops = practice.completedLoops
   var accepted: Bool
   if practiceMode == .followSheet {
    var detected = audio.pitches ?? []
    if detected.isEmpty, let hz = audio.hz, hz.isFinite, hz > 0 {
     let midi = Int((69+12*log2(hz/440)).rounded())
     if (21...108).contains(midi) { detected.insert(midi) }
    }
    accepted = followDetector.observe(pitches:detected,quiet:audio.quiet,attack:audio.attack,time:ProcessInfo.processInfo.systemUptime) && practice.followStrike()
   } else if let pitches = audio.pitches {
    let relevant = practice.relevantPitches(pitches)
    chordFeedback.observe(relevant,expected:practice.feedbackTargets,quiet:audio.quiet,attack:audio.attack)
    heardRange.formUnion(relevant)
    accepted = practice.hearPitches(pitches,quiet:audio.quiet,attack:audio.attack)
    if !accepted && pitches.isEmpty { accepted = practice.hear(audio.hz,quiet:audio.quiet,tuning:session.tuning,attack:audio.attack) }
   } else {
    if let target = practice.expectedMidi {
     let nearest = practice.feedbackTargets.min { abs(log2((audio.hz ?? 1)/(session.tuning[$0] ?? Key(midi:$0).hz))) < abs(log2((audio.hz ?? 1)/(session.tuning[$1] ?? Key(midi:$1).hz))) } ?? target
     let heard = RecognizedPianoNote.resolve(audio.hz,quiet:audio.quiet,expected:nearest,tuning:session.tuning)
     let relevant = heard.map { !practice.relevantPitches([$0.midi]).isEmpty } ?? false
     feedback.observe(relevant ? audio.hz : nil,quiet:audio.quiet || !relevant,expected:nearest,tuning:session.tuning,attack:audio.attack)
     if let note = feedback.note { heardRange.insert(note.midi) }
    }
    accepted = practice.hear(audio.hz,quiet:audio.quiet,tuning:session.tuning,attack:audio.attack)
   }
   if accepted && practice.completedLoops > previousLoops && practiceMode.loopsWithoutDemo {
    _ = lesson.partCompleted(); followRequest = UUID()
   } else if accepted, practice.status == .finished { if lesson.partCompleted() { demonstrate() } }
  }
  .onChange(of:audio.listening) { _, listening in
   if !listening { feedback.clear(); chordFeedback.clear() }
   if !listening && !requestingAudio && lesson.phase == .yourTurn { practice.pause(); lesson.pause() }
  }
  .onChange(of:player.interruptionSerial) { _, _ in if lesson.phase != .idle { pauseLesson() } }
  .onChange(of:player.error) { _, error in
   if let error, lesson.phase == .demonstration { lessonError = error; pauseLesson() }
  }
  .onChange(of:practiceMode) { _, _ in
   let active = lesson.phase == .demonstration || lesson.phase == .waitingForInput || lesson.phase == .yourTurn
   if active { start() } else { stopAndReset() }
  }
  .onChange(of:hands) { _, _ in stopAndReset(); followRequest = UUID() }
  .onChange(of:repeats) { _, _ in stopAndReset() }
  .onChange(of:bpm) { _, _ in if lesson.phase == .demonstration { pauseLesson() } else { player.stop() } }
  .onChange(of:articulation) { _, _ in if lesson.phase == .demonstration { pauseLesson() } else { player.stop() } }
  .onChange(of:scenePhase) { _, phase in
   if phase == .background {
    pauseLesson(); importGeneration = UUID(); importing = false; pendingImport = nil; importError = nil; importRoute = nil; showFileImport = false; editorDraft = nil; editingIndex = nil; resetSongSelection()
   }
  }
  .onAppear {
   visible = true
   if !libraryLoaded { loadLibrary() }
   #if DEBUG
   if CommandLine.arguments.contains("--preview-follow-sheet") || CommandLine.arguments.contains("--preview-practice-modes") { practiceMode = .followSheet }
   if CommandLine.arguments.contains("--verify-song-editing") {
    var edited = SongDraft(song:song); edited.update(0,midi:64,beats:0.5)
    editingIndex = 0; try? applyEditedSong(edited.song())
    print("EDITOR CHECK existing=\(song.playback.first?.midi == 64 && song.playback.first?.beats == 0.5) practiceUpdated=\(practice.current?.midi == 64)")
    var created = SongDraft(); created.title = "Created melody"
    _ = created.insert(relativeTo:created.notes.first?.id,before:false,midi:67,beats:2)
    editingIndex = nil; try? applyEditedSong(created.song())
    print("EDITOR CHECK library=\(library.count == 2) newActive=\(song.title == "Created melody" && song.playback.count == 2) priorPreserved=\(library[0].playback.first?.midi == 64) selectionCleared=\(selection == nil)")
   }
   if CommandLine.arguments.contains("--preview-two-hand-song") {
    let json = """
    {"version":2,"title":"Two-hand practice","keySignature":"C major","beatsPerBar":3,"measures":[{"notes":[{"pitch":"E4","beats":1,"chord":[{"pitch":"C3","hand":"left"}]},{"pitch":"G4","beats":1,"chord":[{"pitch":"C3","hand":"left","tiedFromPrevious":true}]},{"pitch":"C5","beats":1,"chord":[{"pitch":"C3","hand":"left","tiedFromPrevious":true}]}]}]}
    """
    if let imported = try? SongFile.decode(Data(json.utf8)) { library.append(imported.song); songIndex = library.count-1; resetSongSelection() }
   }
   if CommandLine.arguments.contains("--preview-left-treble") {
    let notes = [SheetNote(id:0,midi:64,beats:1,syllable:"",hand:.left),SheetNote(id:1,midi:67,beats:1,syllable:""),SheetNote(id:2,midi:67,beats:2,syllable:"")]
    let example = PracticeSong(beatsPerBar:4,keySignature:.cMajor,staffLayout:.grand,leftHandClef:.treble,title:"Mi4 left, sol4 right",measures:[SheetMeasure(id:0,notes:notes,rest:0)],playback:notes)
    library.append(example); songIndex = library.count-1; resetSongSelection()
   }
   if CommandLine.arguments.contains("--preview-round-review") {
    let notes = [SheetNote(id:0,midi:64,beats:1,syllable:"",hand:.left),SheetNote(id:1,midi:67,beats:1,syllable:""),SheetNote(id:2,midi:67,beats:1,syllable:""),SheetNote(id:3,midi:69,beats:1,syllable:"")]
    library.append(PracticeSong(beatsPerBar:4,keySignature:.cMajor,staffLayout:.grand,leftHandClef:.treble,title:"Morning practice",measures:[SheetMeasure(id:0,notes:notes,rest:0)],playback:notes))
    songIndex = library.count-1; resetSongSelection(); practice.start(advanceOnAttempt:true)
    let heard = CommandLine.arguments.contains("--preview-all-green") ? [64,67,67,69] : [64,66,67,70]
    for midi in heard {
     practice.hearPitches([],quiet:true)
     for _ in 0..<Recognition.matchingFrames { practice.hearPitches([midi],quiet:false) }
    }
    lesson.start(); lesson.demonstrationFinished(); lesson.microphoneStarted(); lesson.partCompleted()
   }
   if CommandLine.arguments.contains("--preview-import-song") {
    let json = """
    {"version":1,"title":"Photo draft — review first","keySignature":"F major","beatsPerBar":2,"measures":[{"notes":[{"pitch":"Bb4","beats":0.75,"uncertain":true},{"pitch":"Bb4","beats":0.25,"tiedFromPrevious":true},{"pitch":"C5","beats":1}]}],"reviewNotes":["Upper-staff melody only. Check it against the photo before Apply."]}
    """
    if let result = try? SongFile.decode(Data(json.utf8)) {
     pendingImport = result; presentPendingImport()
     print("IMPORT CHECK editorOpened=\(editorDraft != nil) libraryUnchanged=\(library.count == 1) reviewComments=\(editorDraft?.reviewNotes.count ?? 0)")
    }
   }
   if CommandLine.arguments.contains("--preview-photo-help") { importRoute = .photoHelp }
   if CommandLine.arguments.contains("--preview-song-editor") { openEditor(new:false) }
   if CommandLine.arguments.contains("--preview-new-song") { openEditor(new:true) }
   if CommandLine.arguments.contains("--preview-song-passage") {
    selection = 3...10; repeats = true; stopAndReset(); followRequest = UUID()
   }
   if CommandLine.arguments.contains("--preview-song-start-cut") {
    selection = nil; marking = true; firstMark = 1; stopAndReset()
   }
   if CommandLine.arguments.contains("--preview-song-cut-lines") {
    selection = 1...1; marking = false; firstMark = nil; stopAndReset(); followRequest = UUID()
   }
   if CommandLine.arguments.contains("--preview-practice-keyboard") {
    selection = 0...3; stopAndReset(); lesson.start(); lesson.demonstrationFinished(); lesson.microphoneStarted()
    practice.start(selection:selection)
    feedback.observe(Key(midi:64).hz,quiet:false,expected:62,tuning:[:],attack:true)
    for _ in 0..<Recognition.matchingFrames { practice.hear(Key(midi:64).hz,quiet:false,tuning:[:]) }
    heardRange.insert(64)
   }
   if CommandLine.arguments.contains("--verify-song-lesson") {
    selection = 0...0; bpm = 140
    Task {
     try? await Task.sleep(for:.milliseconds(200)); start()
     try? await Task.sleep(for:.milliseconds(1100))
     print("LESSON CHECK yourTurn=\(lesson.phase == .yourTurn) speakerOff=\(!player.isPlaying) mockInput=true")
     for _ in 0..<Recognition.matchingFrames { practice.hear(Key(midi:64).hz,quiet:false,tuning:[:]) }
     print("LESSON CHECK wrongRecorded=\(practice.results[0]?[62]?.heard == 64 && practice.status == .finished)")
     for _ in 0..<Recognition.matchingFrames { practice.hear(Key(midi:62).hz,quiet:false,tuning:[:]) }
     if practice.status == .finished && lesson.partCompleted() { demonstrate() }
     try? await Task.sleep(for:.milliseconds(160))
     print("LESSON CHECK replay=\(lesson.phase == .demonstration && player.isPlaying) rounds=\(lesson.completedRounds)")
     pauseLesson()
     try? await Task.sleep(for:.milliseconds(850))
     print("LESSON CHECK paused=\(lesson.phase == .paused) noAutoMic=\(!audio.listening)")
    }
   }
   if CommandLine.arguments.contains("--verify-song-playback") {
    Task {
     await player.play(song:song,selection:0...0,bpm:120,repeats:true)
     try? await Task.sleep(for:.milliseconds(1400))
     print("PLAYBACK CHECK loop=\(player.isPlaying) micOff=\(!audio.listening) keys=\(player.pressedMIDIs.sorted()) repeatedStrikes=\(player.strikeSerial > 1) error=\(player.error ?? "none")")
     player.stop()
     print("PLAYBACK CHECK stopped=\(!player.isPlaying && !player.isPreparing) keysReleased=\(player.pressedMIDIs.isEmpty)")
     await player.play(song:song,selection:0...0,bpm:120,repeats:false,articulation:.legato)
     try? await Task.sleep(for:.milliseconds(1200))
     print("PLAYBACK CHECK finished=\(!player.isPlaying && !player.isPreparing) keysReleased=\(player.pressedMIDIs.isEmpty) error=\(player.error ?? "none")")
     player.stop()
    }
   }
   if CommandLine.arguments.contains("--preview-song-progress") {
    practice.start()
    for _ in 0..<34 {
     if let note = practice.current {
      practice.hear(nil,quiet:true,tuning:[:])
      for _ in 0..<Recognition.matchingFrames { practice.hear(Key(midi:note.midi).hz,quiet:false,tuning:[:]) }
     }
    }
   }
   if CommandLine.arguments.contains("--preview-wrong-song-note") {
    if practice.status == .ready { practice.start(selection:selection) }
    practice.hear(nil,quiet:true,tuning:[:])
    let wrong = (practice.current?.midi ?? 62)+2
    for _ in 0..<3 { practice.hear(Key(midi:wrong).hz,quiet:false,tuning:[:]) }
   }
   #endif
  }
  .onDisappear { visible = false; pauseLesson() }
  .pianoKeepsScreenAwake(visible && (hearing || lesson.phase == .demonstration || lesson.phase == .waitingForInput || (lesson.phase == .yourTurn && audio.listening)))
  .sheet(item:$editorDraft) { draft in
   SongEditorView(initial:draft,tempo:bpm,articulation:articulation,onApply:applyEditedSong).presentationDetents([.large])
  }
  .sheet(item:$importRoute,onDismiss:presentPendingImport) { route in
   if route == .photoHelp { PhotoSongHelpView() }
   else { PasteSongView { result in pendingImport = result; importRoute = nil } }
  }
  .fileImporter(isPresented:$showFileImport,allowedContentTypes:[.json,.plainText]) { result in
   switch result {
   case .success(let url): importFile(url)
   case .failure(let error):
    if (error as NSError).code != NSUserCancelledError { importError = error.localizedDescription }
   }
  }
  .confirmationDialog("Delete \(song.title)?",isPresented:$confirmingDelete,titleVisibility:.visible) {
   Button("Delete from this iPhone",role:.destructive) { deleteSong() }
  } message: { Text("This removes the saved song. Keep its original JSON if you want to import it again.") }
  .alert("Cannot import song",isPresented:Binding(get:{importError != nil},set:{ if !$0 { importError = nil } })) {
   Button("OK") { importError = nil }
  } message: { Text(importError ?? "") }
 }
 private func importFile(_ url: URL) {
  guard scenePhase != .background else { return }
  let id = UUID(); importGeneration = id; importing = true
  Task {
   do {
    let result = try await Task.detached(priority:.userInitiated) { try SongFile.read(url) }.value
    guard importGeneration == id else { return }
    importing = false; pendingImport = result
    // Let the Files picker finish dismissing before presenting the editor.
    try? await Task.sleep(for:.milliseconds(250))
    guard importGeneration == id else { return }
    presentPendingImport()
   } catch {
    guard importGeneration == id else { return }
    importing = false; importError = error.localizedDescription
   }
  }
 }
 private func presentPendingImport() {
  guard importRoute == nil, editorDraft == nil, !showFileImport, scenePhase != .background, let result = pendingImport else { return }
  pendingImport = nil; stopAndReset(); editingIndex = nil
  var draft = SongDraft(song:result.song); draft.reviewNotes = result.reviewNotes
  editorDraft = draft
 }
 private func loadLibrary() {
  libraryLoaded = true
  do {
   #if DEBUG
   if CommandLine.arguments.contains("--preview-songs") && !CommandLine.arguments.contains("--verify-song-storage") { library = [.christmas]; return }
   #endif
   if let saved = try SongLibraryStore.local.load() { library = saved }
   #if DEBUG
   if CommandLine.arguments.contains("--verify-song-storage") { print("STORAGE CHECK restoredSongs=\(library.count) titles=\(library.map(\.title))") }
   #endif
   loadFailed = false; libraryError = nil; songIndex = min(songIndex,library.count-1); resetSongSelection()
  } catch {
   loadFailed = true; libraryError = "Could not load saved songs: \(error.localizedDescription) Saved files have been preserved. Retry before saving changes."
  }
 }
 private func saveLibrary(_ songs: [PracticeSong]) throws {
  guard !loadFailed else { throw SongImportError(message:"Saved songs could not be loaded. Close the editor and retry loading before saving changes.") }
  #if DEBUG
  if CommandLine.arguments.contains("--preview-songs") && !CommandLine.arguments.contains("--verify-song-storage") { return }
  #endif
  try SongLibraryStore.local.save(songs)
 }
 private func applyEditedSong(_ updated: PracticeSong) throws {
  var proposed = library
  let index: Int
  if let editingIndex, proposed.indices.contains(editingIndex) { index = editingIndex; proposed[index] = updated }
  else { proposed.append(updated); index = proposed.count-1 }
  // Commit to disk first. A failed write leaves both the library and draft intact.
  try saveLibrary(proposed)
  library = proposed; songIndex = index; libraryError = nil
  editorDraft = nil; editingIndex = nil; resetSongSelection()
 }
 private func deleteSong() {
  guard library.count > 1, library.indices.contains(songIndex) else { return }
  var proposed = library; proposed.remove(at:songIndex)
  do {
   try saveLibrary(proposed); pauseLesson(); library = proposed; songIndex = min(songIndex,library.count-1)
   libraryError = nil; resetSongSelection()
  } catch { libraryError = "Could not delete song: \(error.localizedDescription)" }
 }
 private func openEditor(new: Bool) {
  importGeneration = UUID(); importing = false; pendingImport = nil
  stopAndReset(); marking = false; firstMark = nil; markerMessage = nil
  editingIndex = new ? nil : songIndex
  editorDraft = new ? SongDraft() : SongDraft(song:song)
 }
 private func resetSongSelection() {
  selection = nil; selectionBeforeMark = nil; marking = false; firstMark = nil; markerMessage = nil
  stopAndReset(); followRequest = UUID()
 }
 private func mark(_ index: Int) {
  guard marking else { return }
  if let first = firstMark {
   guard index >= first else { markerMessage = "Place the end at or after the start line."; return }
   selection = first...index; firstMark = nil; marking = false; markerMessage = nil
   stopAndReset(); followRequest = UUID()
  } else {
   // First tap is only a pending start cut, never a selected one-note area.
   firstMark = index; markerMessage = nil
  }
 }
 private func moveStart(_ boundary: Int) {
  if let selection {
   let moved = SongPassage.movingStart(selection,to:boundary,count:song.playback.count)
   guard moved != selection else { return }
   self.selection = moved; stopAndReset()
  } else if firstMark != nil { firstMark = min(song.playback.count-1,max(0,boundary)) }
 }
 private func moveEnd(_ boundary: Int) {
  guard let selection else { return }
  let moved = SongPassage.movingEnd(selection,to:boundary,count:song.playback.count)
  guard moved != selection else { return }
  self.selection = moved; stopAndReset()
 }
 private func stopAndReset() {
  operation = UUID(); requestingAudio = false; lesson = SongLesson(); lessonError = nil; feedback.clear(); chordFeedback.clear(); heardRange = []
  followDetector.reset()
  player.stop(); audio.stop(); practice = SongPractice(notes:song.playback,selection:selection,hands:hands)
 }
 private func pauseLesson() {
  operation = UUID(); requestingAudio = false; followDetector.reset(requireRelease:true); lesson.pause(); practice.pause(); feedback.clear(); chordFeedback.clear()
  player.stop(); audio.stop()
 }
 private func restartFollowing(_ index: Int) {
  guard practiceMode == .followSheet, !requestingAudio, range.contains(index) else { return }
  let wasListening = audio.listening && lesson.phase == .yourTurn
  guard practice.restartFollowing(at:index,selection:selection) else { return }
  followDetector.reset(requireRelease:true)
  feedback.clear(); chordFeedback.clear(); heardRange = []; lessonError = nil
  operation = UUID(); player.stop()
  lesson.start(mode:.followSheet)
  if wasListening { lesson.microphoneStarted() }
  else {
   audio.stop(); practice.pause(); lesson.pause()
  }
 }
 private func start() {
  let wasPlayingSound = player.isPlaying || player.isPreparing
  stopAndReset()
  guard range.contains(where:{ index in song.playback[index].tones.contains { hands.includes($0.hand) } }) else {
   lessonError = "This passage has no notes for the selected hand."; return
  }
  lesson.start(mode:practiceMode)
  if practiceMode.loopsWithoutDemo {
   practice.start(selection:selection,repeatPassage:true,advanceOnAttempt:practiceMode != .followSheet); beginListening(afterSound:wasPlayingSound)
  } else { demonstrate() }
 }
 private func demonstrate() {
  let id = UUID(); operation = id; requestingAudio = false; feedback.clear(); chordFeedback.clear(); heardRange = []
  audio.stop(); player.stop()
  followRequest = UUID()
  let passage = selection, tempo = bpm, style = articulation
  Task {
   guard visible && operation == id && lesson.phase == .demonstration else { return }
   await player.play(song:song,selection:passage,bpm:tempo,repeats:false,articulation:style,hands:hands) {
    guard visible && operation == id && lesson.demonstrationFinished() else { return }
    practice.start(selection:passage,repeatPassage:false,advanceOnAttempt:true)
    beginListening(afterSound:true)
   }
  }
 }
 private func resume() {
  lessonError = nil; lesson.resume()
  if lesson.phase == .demonstration { demonstrate() }
  else if lesson.phase == .waitingForInput { practice.resume(); beginListening(afterSound:false) }
 }
 private func beginListening(afterSound: Bool) {
  let id = UUID(); operation = id; requestingAudio = true; feedback.clear(); chordFeedback.clear(); followRequest = UUID()
  Task {
   if afterSound { try? await Task.sleep(for:.milliseconds(300)) }
   guard visible && operation == id && lesson.phase == .waitingForInput else { return }
   #if DEBUG
   if CommandLine.arguments.contains("--verify-song-lesson") {
    requestingAudio = false; lesson.microphoneStarted(); return
   }
   #endif
   await audio.start(songRecognition:true,tuning:session.tuning)
   guard operation == id else { return }
   requestingAudio = false
   if audio.listening { lesson.microphoneStarted() }
   else { practice.pause(); lesson.pause() }
  }
 }
}

// Draw standard treble staff positions, with F-sharp supplied by the G-major
// key signature. Other accidentals are explicit, including a natural F heard.
enum ScoreInk {
 static let spacing = 15.0
 static func y(_ midi: Int, bottom: Double,keySignature: SongKey = .gMajor,bass: Bool = false) -> Double {
  let clef: SongClef = bass ? .bass : .treble
  return bottom-Double(clef.stepsAboveBottom(midi,key:keySignature))*spacing/2
 }
 static func bounds(_ midis: [Int],keySignature: SongKey = .gMajor,bass: Bool = false) -> (bottom: Double,height: Double) {
  let offsets = midis.map { y($0,bottom:136,keySignature:keySignature,bass:bass) }
  let shift = -min(0,(offsets.min() ?? 136)-50)
  let bottom = 136+shift
  return (bottom,max(220,max(bottom,(offsets.max() ?? 136)+shift)+75))
 }
 static func staff(_ context: GraphicsContext, width: Double, bottom: Double, signature: Bool = true,keySignature: SongKey = .gMajor,bass: Bool = false) {
  var lines = Path()
  for i in 0..<5 {
   let y = bottom - Double(i)*spacing
   lines.move(to: CGPoint(x: 8, y: y)); lines.addLine(to: CGPoint(x: width-8, y: y))
  }
  context.stroke(lines, with: .color(.secondary.opacity(0.7)), lineWidth: 1)
  context.draw(Text(bass ? "𝄢" : "𝄞").font(.system(size: bass ? 43 : 58)), at: CGPoint(x: 28, y: bottom-27))
  if signature { context.draw(Text(keySignature == .fMajor ? "♭" : "♯").font(.system(size:25)),at:CGPoint(x:55,y:bottom-(keySignature == .fMajor ? (bass ? 15 : 30) : (bass ? 45 : 60)))) }
 }
 static func rest(_ context: GraphicsContext,beats: Double,x: Double,bottom: Double) {
  guard beats > 0 else { return }
  let value = SongNoteDuration(rawValue:beats) ?? .quarter, cy = bottom-30
  // Draw rests as vectors: the system text font does not reliably contain
  // musical rest glyphs on iPhone, where they otherwise appear as boxes.
  if value.baseBeats >= 2 {
   let y = value.baseBeats == 4 ? bottom-45 : bottom-36
   context.fill(Path(CGRect(x:x-7,y:y,width:14,height:6)),with:.color(.primary))
  } else if value.baseBeats == 1 {
   var path = Path(); path.move(to:CGPoint(x:x+4,y:cy-24))
   path.addLine(to:CGPoint(x:x-3,y:cy-11)); path.addLine(to:CGPoint(x:x+6,y:cy+1)); path.addLine(to:CGPoint(x:x-2,y:cy+10))
   path.addQuadCurve(to:CGPoint(x:x+4,y:cy+23),control:CGPoint(x:x-11,y:cy+12))
   path.addQuadCurve(to:CGPoint(x:x-6,y:cy+14),control:CGPoint(x:x-8,y:cy+25))
   path.addQuadCurve(to:CGPoint(x:x-4,y:cy+4),control:CGPoint(x:x-10,y:cy+7))
   path.addLine(to:CGPoint(x:x-1,y:cy+1)); path.addLine(to:CGPoint(x:x-10,y:cy-11)); path.closeSubpath()
   context.fill(path,with:.color(.primary))
  } else {
   let flags = value.baseBeats == 0.25 ? 2 : 1
   var stem = Path(); stem.move(to:CGPoint(x:x+7,y:cy-13)); stem.addLine(to:CGPoint(x:x-4,y:cy+22))
   context.stroke(stem,with:.color(.primary),lineWidth:2)
   for flag in 0..<flags {
    let y = cy-11+Double(flag)*12, offset = Double(flag)*4
    context.fill(Path(ellipseIn:CGRect(x:x-7-offset,y:y-4,width:8,height:8)),with:.color(.primary))
    var hook = Path(); hook.move(to:CGPoint(x:x-3-offset,y:y+3))
    hook.addQuadCurve(to:CGPoint(x:x+7-offset,y:y-2),control:CGPoint(x:x+4-offset,y:y+5))
    context.stroke(hook,with:.color(.primary),lineWidth:2)
   }
  }
  if value.dotted { context.fill(Path(ellipseIn:CGRect(x:x+12,y:cy-2,width:3,height:3)),with:.color(.primary)) }
 }
 static func tie(_ context: GraphicsContext,from: Double,to: Double,y: Double) {
  var path = Path(); path.move(to:CGPoint(x:from,y:y))
  path.addQuadCurve(to:CGPoint(x:to,y:y),control:CGPoint(x:(from+to)/2,y:y+14))
  context.stroke(path,with:.color(.secondary),lineWidth:1.3)
 }
 static func note(_ context: GraphicsContext, midi: Int, x: Double, bottom: Double, beats: Double, color: Color, forceAccidental: Bool = false,keySignature: SongKey = .gMajor,annotation: String? = nil,bass: Bool = false) {
  let yy = y(midi,bottom:bottom,keySignature:keySignature,bass:bass)
  var ledger = Path()
  if yy > bottom { for line in stride(from: bottom+spacing, through: yy+0.1, by: spacing) { ledger.move(to: CGPoint(x:x-14,y:line)); ledger.addLine(to: CGPoint(x:x+14,y:line)) } }
  if yy < bottom-4*spacing { for line in stride(from: bottom-5*spacing, through: yy-0.1, by: -spacing) { ledger.move(to: CGPoint(x:x-14,y:line)); ledger.addLine(to: CGPoint(x:x+14,y:line)) } }
  context.stroke(ledger, with: .color(color), lineWidth: 1)
  let ellipse = Path(ellipseIn: CGRect(x:x-10,y:yy-6.5,width:20,height:13))
  let duration = SongNoteDuration(rawValue:beats) ?? .quarter
  if duration.baseBeats >= 2 { context.stroke(ellipse, with: .color(color), lineWidth: 2) }
  else { context.fill(ellipse, with: .color(color)) }
  let down = SongNotation.naturalPitch(midi,key:keySignature) >= (bass ? 50 : 71)
  let stemX = x + (down ? -9 : 9), end = yy + (down ? 38 : -38)
  if duration.baseBeats < 4 {
   var stem = Path(); stem.move(to:CGPoint(x:stemX,y:yy)); stem.addLine(to:CGPoint(x:stemX,y:end))
   context.stroke(stem,with:.color(color),lineWidth:1.5)
   for index in 0..<duration.flags {
    let flagY = end+Double(index)*(down ? -7 : 7)
    var flag = Path(); flag.move(to:CGPoint(x:stemX,y:flagY))
    flag.addQuadCurve(to:CGPoint(x:stemX+10,y:flagY+(down ? -21 : 21)),control:CGPoint(x:stemX+22,y:flagY+(down ? -7 : 7)))
    context.stroke(flag,with:.color(color),lineWidth:2)
   }
  }
  if duration.dotted { context.fill(Path(ellipseIn:CGRect(x:x+15,y:yy-3,width:4,height:4)),with:.color(color)) }
  let natural = SongNotation.naturalPitch(midi,key:keySignature), value = midi-SongNotation.naturalPitch(midi,key:keySignature)
  let implied = SongNotation.defaultAccidental(natural,key:keySignature)
  let fallback: String? = value != implied || forceAccidental ? SongNotation.symbol(value) : nil
  let accidental = annotation ?? fallback
  if let accidental { context.draw(Text(accidental).font(.system(size: 22)).foregroundColor(color), at: CGPoint(x:x-22,y:yy)) }
 }
}

extension SongHand {
 var color: Color { self == .left ? .blue : .purple }
}
struct SongHandLegend: View {
 var body: some View {
  HStack(spacing:18) {
   Label("L · Left hand",systemImage:"hand.raised.fill").foregroundStyle(SongHand.left.color)
   Label("R · Right hand",systemImage:"hand.raised.fill").foregroundStyle(SongHand.right.color)
  }.font(.caption.bold())
 }
}
struct SongScoreLayout {
 let right: (bottom: Double,height: Double)
 let left: (bottom: Double,height: Double)?
 let leftClef: SongClef
 private var leftOffset: Double { right.height-100 }
 var height: Double { left.map { $0.height+leftOffset } ?? right.height }
 init(notes: [SheetNote],key: SongKey,wrong: HandPitch? = nil,grandStaff: Bool = false,leftClef: SongClef = .bass,extraTones: [HandPitch] = []) {
  self.leftClef = leftClef
  let tones = notes.flatMap(\.tones)+extraTones
  right = ScoreInk.bounds(tones.filter { $0.hand == .right }.map(\.midi)+(wrong?.hand == .right ? [wrong!.midi] : []),keySignature:key)
  left = (grandStaff || tones.contains { $0.hand == .left } || wrong?.hand == .left) ? ScoreInk.bounds(tones.filter { $0.hand == .left }.map(\.midi)+(wrong?.hand == .left ? [wrong!.midi] : []),keySignature:key,bass:leftClef == .bass) : nil
 }
 func isBass(_ hand: SongHand) -> Bool { hand == .left && leftClef == .bass }
 func bottom(for hand: SongHand) -> Double { hand == .left ? (left.map { leftOffset+$0.bottom } ?? right.bottom) : right.bottom }
 func drawStaff(_ context: GraphicsContext,width: Double,key: SongKey,meter: Int) {
  ScoreInk.staff(context,width:width,bottom:right.bottom,signature:key != .cMajor,keySignature:key)
  context.draw(Text("\(meter)\n4").font(.system(size:19,weight:.semibold)),at:CGPoint(x:76,y:right.bottom-30))
  if left != nil {
   let bottom = bottom(for:.left)
   ScoreInk.staff(context,width:width,bottom:bottom,signature:key != .cMajor,keySignature:key,bass:leftClef == .bass)
   context.draw(Text("\(meter)\n4").font(.system(size:19,weight:.semibold)),at:CGPoint(x:76,y:bottom-30))
   context.draw(Text("R · Right hand").font(.system(size:11,weight:.semibold)).foregroundColor(SongHand.right.color),at:CGPoint(x:63,y:right.bottom-78))
   context.draw(Text("L · Left hand").font(.system(size:11,weight:.semibold)).foregroundColor(SongHand.left.color),at:CGPoint(x:63,y:bottom-78))
   var line = Path(); line.move(to:CGPoint(x:8,y:right.bottom-60)); line.addLine(to:CGPoint(x:8,y:bottom))
   context.stroke(line,with:.color(.secondary),lineWidth:2)
  }
 }
 func drawSymbol(_ context: GraphicsContext,symbol: SongStaffSymbol,x: Double,previousX: Double?,key: SongKey,dim: Bool = false,annotation: String? = nil,hands: SongHands = .both,result: Bool? = nil) {
  guard symbol.hand == .right || left != nil else { return }
  let bottom = bottom(for:symbol.hand)
  if let midi = symbol.midi {
   ScoreInk.note(context,midi:midi,x:x,bottom:bottom,beats:symbol.beats,color:(result.map { $0 ? Color.green : Color.red } ?? symbol.hand.color).opacity(dim || !hands.includes(symbol.hand) ? 0.3 : 1),keySignature:key,annotation:annotation,bass:isBass(symbol.hand))
   if let previousX { ScoreInk.tie(context,from:previousX+12,to:x-12,y:ScoreInk.y(midi,bottom:bottom,keySignature:key,bass:isBass(symbol.hand))+17) }
  } else { ScoreInk.rest(context,beats:symbol.beats,x:x,bottom:bottom) }
 }
 func drawSharedRest(_ context: GraphicsContext,beats: Double,x: Double) {
  ScoreInk.rest(context,beats:beats,x:x,bottom:right.bottom)
  if left != nil { ScoreInk.rest(context,beats:beats,x:x,bottom:bottom(for:.left)) }
 }
 func drawBar(_ context: GraphicsContext,x: Double) {
  for hand in SongHand.allCases where hand == .right || left != nil {
   let bottom = bottom(for:hand)
   var path = Path(); path.move(to:CGPoint(x:x,y:bottom-60)); path.addLine(to:CGPoint(x:x,y:bottom))
   context.stroke(path,with:.color(.secondary),lineWidth:1)
  }
 }
}

private struct ContinuousSongStaff: View {
 @Environment(\.pianoTheme) private var theme
 let song: PracticeSong
 let hands: SongHands
 let results: SongAttemptResults
 let grades: [Int:Bool]
 let position: Int
 let wrong: Int?
 let selection: ClosedRange<Int>?
 let pendingStart: Int?
 let marking: Bool
 let following: Bool
 let followRequest: UUID
 let onMark: (Int) -> Void
 let onMoveStart: (Int) -> Void
 let onMoveEnd: (Int) -> Void
 let onEditBegan: () -> Void
 @State private var draggingCut = false
 private let slot = 110.0
 private var header: Double { (song.playback.first?.restBefore ?? 0) > 0 ? 132 : 92 }
 private var wrongHand: SongHand {
  guard let wrong, song.playback.indices.contains(position) else { return .right }
  return song.playback[position].tones.min { abs($0.midi-wrong) < abs($1.midi-wrong) }?.hand ?? .right
 }
 private var reviewWrongNotes: [HandPitch] {
  results.flatMap { index,answers -> [HandPitch] in
   guard song.playback.indices.contains(index) else { return [] }
   return answers.values.filter { !$0.correct }.map { attempt in
    HandPitch(midi:attempt.heard,hand:song.playback[index].tones.first { $0.midi == attempt.expected }?.hand ?? .right)
   }
  }
 }
 private var layout: SongScoreLayout { SongScoreLayout(notes:song.playback,key:song.keySignature,wrong:wrong.map { HandPitch(midi:$0,hand:wrongHand) },grandStaff:song.usesGrandStaff,leftClef:song.effectiveLeftClef,extraTones:reviewWrongNotes) }
 private var bottom: Double { layout.right.bottom }
 private var height: Double { layout.height }
 var body: some View {
  GeometryReader { geometry in
   ScrollViewReader { reader in
    ScrollView(.horizontal) {
     ZStack(alignment: .topLeading) {
      Canvas { context, size in
       let score = layout, height = size.height
       score.drawStaff(context,width:size.width,key:song.keySignature,meter:song.beatsPerBar)
       let annotations = SongNotation.toneAccidentals(measures:song.measures,key:song.keySignature)
       let ends = Set(song.measures.compactMap { $0.notes.last?.id })
       let rests = Dictionary(uniqueKeysWithValues:song.measures.filter { $0.rest > 0 }.compactMap { bar in bar.notes.last.map { ($0.id,bar.rest) } })
       if let selection {
        let first = header+Double(selection.lowerBound)*slot
        let width = Double(selection.count)*slot
        context.fill(Path(roundedRect:CGRect(x:first,y:8,width:width,height:height-16),cornerRadius:8),with:.color(.blue.opacity(0.10)))
       }
       let symbols = SongNotation.staffSymbols(notes:song.playback,measureEnds:ends,trailingRests:rests)
       for symbol in symbols {
        let note = song.playback[symbol.step], x = header+Double(symbol.step)*slot+28
        let included = selection.map { $0.overlaps(symbol.step...symbol.lastStep) } ?? true
        score.drawSymbol(context,symbol:symbol,x:x,previousX:symbol.tieFromStep.map { header+Double($0)*slot+28 },key:song.keySignature,dim:!included,annotation:symbol.midi.flatMap { annotations[note.id]?[$0] },hands:hands,result:symbol.midi.flatMap { SongAttemptReview.grade(results,steps:symbol.step...symbol.lastStep,midi:$0) })
       }
       for (index,note) in song.playback.enumerated() {
        let x = header + Double(index)*slot + 28
        let included = selection?.contains(index) ?? true
        let active = index == position && included && !marking
        if active {
         context.fill(Path(roundedRect: CGRect(x:x-24,y:8,width:48,height:height-16), cornerRadius: 9), with: .color(.orange.opacity(0.20)))
        }
        if let correct = grades[index] {
         context.draw(Text(Image(systemName:correct ? "checkmark.circle.fill" : "xmark.circle.fill")).font(.system(size:12)).foregroundColor(correct ? .green : .red),at:CGPoint(x:x,y:height-58))
        }
        for attempt in (results[index]?.values.sorted { $0.expected < $1.expected } ?? []) where !attempt.correct {
         let hand = note.tones.first { $0.midi == attempt.expected }?.hand ?? .right
         ScoreInk.note(context,midi:attempt.heard,x:x+41,bottom:score.bottom(for:hand),beats:1,color:.red,forceAccidental:true,keySignature:song.keySignature,bass:score.isBass(hand))
        }
        context.draw(Text(note.syllable).font(.system(size: 12)), at: CGPoint(x:x,y:height-36))
        context.draw(Text(note.tones.map { "\($0.hand.short) \(Key(midi:$0.midi).practiceName(in:song.keySignature))" }.joined(separator:" · ")).font(.system(size: 11)).foregroundColor(active ? theme.accent : .secondary), at: CGPoint(x:x,y:height-17))
        if ends.contains(note.id) {
         score.drawBar(context,x:x+72)
        }
        score.drawSharedRest(context,beats:note.restBefore,x:x-43)
        if let rest = rests[note.id] { score.drawSharedRest(context,beats:rest,x:x+50) }
        if active, let wrong {
         ScoreInk.note(context, midi: wrong, x: x+43, bottom: score.bottom(for:wrongHand), beats: 1, color:.red,forceAccidental:true,keySignature:song.keySignature,bass:score.isBass(wrongHand))
        }
       }
      }
      HStack(spacing: 0) {
       Color.clear.frame(width: header).id("song-start")
       ForEach(song.playback.indices, id: \.self) { index in
        Button { onMark(index) } label: {
         Color.clear.frame(width:slot,height:height).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!marking).id(index)
         .accessibilityLabel("\(index+1): \(song.playback[index].tones.map { "\($0.hand.title): \(Key(midi:$0.midi).practiceName(in:song.keySignature))" }.joined(separator:", "))\(index == position ? ", play this note" : "")\(selection?.contains(index) == true ? ", in selected passage" : "")")
         .accessibilityValue(grades[index].map { $0 ? "Correct" : "Try again" } ?? (results[index] == nil ? "Not played" : "In progress"))
         .accessibilityHint(marking ? "Tap to mark the start or end of your passage" : "Use Mark passage to select notes")
       }
       Color.clear.frame(width: geometry.size.width*0.7)
      }
      if let start = pendingStart ?? selection?.lowerBound {
       cutHandle("Start",boundary:start,isStart:true)
      }
      if pendingStart == nil, let selection {
       cutHandle("End",boundary:selection.upperBound+1,isStart:false)
      }
     }.frame(width: header+Double(song.playback.count)*slot+geometry.size.width*0.7, height: height)
      .coordinateSpace(name:"passageStaff")
    }
    .onAppear {
     if position == 0 { reader.scrollTo("song-start", anchor: .leading) }
     else { reader.scrollTo(min(position,song.playback.count-1), anchor: UnitPoint(x:0.25,y:0.5)) }
    }
    .onChange(of: position) { _, value in
     guard following && !marking && !draggingCut else { return }
     withAnimation(.easeInOut(duration:0.22)) {
      if value == 0 { reader.scrollTo("song-start", anchor: .leading) }
      else { reader.scrollTo(min(value,song.playback.count-1), anchor: UnitPoint(x:0.25,y:0.5)) }
     }
    }
    .onChange(of:followRequest) { _, _ in
     withAnimation(.easeInOut(duration:0.22)) {
      if position == 0 { reader.scrollTo("song-start",anchor:.leading) }
      else { reader.scrollTo(min(position,song.playback.count-1),anchor:UnitPoint(x:0.25,y:0.5)) }
     }
    }
   }
  }.frame(height:height).background(theme.paper,in:RoundedRectangle(cornerRadius:theme.radius))
   .overlay(RoundedRectangle(cornerRadius:theme.radius).stroke(theme.border,lineWidth:1).allowsHitTesting(false))
 }
 private func cutHandle(_ title: String,boundary: Int,isStart: Bool) -> some View {
  VStack(spacing:3) {
   Text(title).font(.caption2.bold()).foregroundStyle(.blue)
   Image(systemName:"arrow.left.and.right").font(.system(size:10,weight:.bold))
    .foregroundStyle(.white).frame(width:24,height:24).background(.blue,in:Circle())
   Rectangle().fill(.blue).frame(width:3)
  }
  .frame(width:44,height:height-16).contentShape(Rectangle())
  .position(x:header+Double(boundary)*slot,y:height/2)
  .highPriorityGesture(DragGesture(minimumDistance:3,coordinateSpace:.named("passageStaff"))
   .onChanged { value in
    if !draggingCut { draggingCut = true; onEditBegan() }
    let snapped = Int(((value.location.x-header)/slot).rounded())
    if isStart { onMoveStart(snapped) } else { onMoveEnd(snapped) }
   }
   .onEnded { _ in draggingCut = false })
  .accessibilityElement(children:.ignore)
  .accessibilityLabel("\(title) cut line")
  .accessibilityValue(isStart ? "Before note \(boundary+1)" : "After note \(boundary)")
  .accessibilityHint("Drag horizontally to move the cut one note at a time")
  .accessibilityAdjustableAction { direction in
   let moved = boundary + (direction == .increment ? 1 : -1)
   onEditBegan()
   if isStart { onMoveStart(moved) } else { onMoveEnd(moved) }
  }
 }
}

private struct SongPianoKeyboard: View {
 @Environment(\.pianoTheme) private var theme
 let layout: SongKeyboardLayout
 let pressed: Set<Int>
 let strike: Int?
 let currentMidi: Int?
 let correct: Bool?
 let keySignature: SongKey
 var correctMIDIs: Set<Int>? = nil
 private var keyColor: Color { correct.map { $0 ? .green : .red } ?? theme.accent }
 @State private var pulse = false
 private let whiteHeight = 120.0
 private let blackHeight = 76.0
 var body: some View {
  VStack(alignment:.leading,spacing:8) {
   HStack {
    Label("Piano keys",systemImage:"pianokeys").font(.caption.bold())
    Spacer()
    Text(pressed.isEmpty ? "Listen or play to light up keys" : pressed.sorted().map { Key(midi:$0).practiceName(in:keySignature) }.joined(separator:" + "))
     .font(.caption).foregroundStyle(pressed.isEmpty ? Color.secondary : keyColor)
   }
   GeometryReader { geometry in
    let width = max(30,geometry.size.width/Double(layout.whiteKeys.count))
    ScrollViewReader { reader in
     ScrollView(.horizontal) {
      ZStack(alignment:.topLeading) {
       HStack(spacing:0) {
        ForEach(layout.whiteKeys,id: \.self) { midi in
         pianoKey(midi,black:false,width:width,height:whiteHeight).id(midi)
        }
       }
       ForEach(layout.blackKeys,id: \.self) { midi in
        pianoKey(midi,black:true,width:width*0.62,height:blackHeight)
         .position(x:(layout.center(of:midi) ?? 0)*width,y:blackHeight/2)
         .id(midi)
       }
      }.frame(width:Double(layout.whiteKeys.count)*width,height:whiteHeight+4,alignment:.topLeading)
     }.scrollIndicators(.hidden)
      .onChange(of:pressed) { _, notes in
       if let midi = notes.sorted().last { withAnimation(.easeOut(duration:0.1)) { reader.scrollTo(midi,anchor:.center) } }
      }
    }
   }.frame(height:whiteHeight+4)
  }.accessibilityElement(children:.contain)
   .task(id:strike) {
    guard strike != nil else { pulse = false; return }
    pulse = true
    do { try await Task.sleep(for:.milliseconds(90)) } catch { return }
    pulse = false
   }
 }
 private func pianoKey(_ midi: Int,black: Bool,width: Double,height: Double) -> some View {
  let down = pressed.contains(midi)
  let color = correctMIDIs.map { $0.contains(midi) ? Color.green : Color.red } ?? keyColor
  let fresh = down && pulse && (correctMIDIs != nil || midi == currentMidi)
  return VStack(spacing:2) {
   Spacer(minLength:0)
   Text(Key(midi:midi).solfege(in:keySignature)).font(.system(size:black ? 8 : 10,weight:.semibold))
   Text("\(midi/12-1)").font(.system(size:black ? 8 : 9))
  }
  .padding(.bottom,black ? 6 : 8)
  .frame(width:width,height:height)
  .background(down ? color : (black ? Color.black : Color.white),in:RoundedRectangle(cornerRadius:4))
  .foregroundStyle(down || black ? Color.white : Color.black)
  .overlay(RoundedRectangle(cornerRadius:4).stroke(down ? Color.orange : Color.gray.opacity(0.55),lineWidth:down ? (fresh ? 3 : 2) : 1))
  .shadow(color:.black.opacity(black ? 0.20 : 0.04),radius:black ? 2 : 0,y:2)
  .offset(y:down ? (fresh ? 4 : 2) : 0)
  .animation(.easeOut(duration:0.06),value:down)
  .animation(.easeOut(duration:0.06),value:fresh)
  .accessibilityElement(children:.ignore)
  .accessibilityLabel(Key(midi:midi).practiceName(in:keySignature))
  .accessibilityValue(down ? "Pressed" : "Released")
 }
}

// A vertically scrolling page of systems, with no horizontal score scrolling.
private struct FullSongSheet: View {
 @Environment(\.pianoTheme) private var theme
 let song: PracticeSong
 let hands: SongHands
 let position: Int
 let selection: ClosedRange<Int>?
 let onRestart: (Int) -> Void
 @State private var pageWidth = 350.0
 private var systemWidth: Double { max(pageWidth,780) }
 private var sheetScale: Double { pageWidth/systemWidth }
 private var rows: [Range<Int>] {
  SongSheetRows.make(notes:song.playback,measureEnds:Set(song.measures.compactMap { $0.notes.last?.id }),width:systemWidth)
 }
 var body: some View {
  VStack(spacing:18) {
   Text(song.title).font(.headline).padding(.top,12)
   Label("Tap a note to start again from there",systemImage:"hand.tap").font(.caption).foregroundStyle(theme.accent)
   ForEach(Array(rows.enumerated()),id:\.offset) { _, row in
    let notes = Array(song.playback[row])
    let score = SongScoreLayout(notes:notes,key:song.keySignature,grandStaff:song.usesGrandStaff,leftClef:song.effectiveLeftClef)
    Canvas { context,physicalSize in
     context.scaleBy(x:sheetScale,y:sheetScale)
     let size = CGSize(width:systemWidth,height:score.height-12)
     let header = 100.0
     let slot = (size.width-header-14)/Double(max(1,row.count))
     let xFor: (Int) -> Double = { header+Double($0-row.lowerBound)*slot+slot/2 }
     let ends = Set(song.measures.compactMap { $0.notes.last?.id })
     let rests = Dictionary(uniqueKeysWithValues:song.measures.filter { $0.rest > 0 }.compactMap { bar in bar.notes.last.map { ($0.id,bar.rest) } })
     let annotations = SongNotation.toneAccidentals(measures:song.measures,key:song.keySignature)
     score.drawStaff(context,width:size.width,key:song.keySignature,meter:song.beatsPerBar)
     for index in row {
      let x = xFor(index)
      if index == position {
       context.fill(Path(roundedRect:CGRect(x:x-slot/2,y:4,width:slot,height:size.height-8),cornerRadius:6),with:.color(theme.accent.opacity(0.18)))
      }
     }
     // Build symbols per system so a held note is shown again after a line break.
     for symbol in SongNotation.staffSymbols(notes:notes,measureEnds:ends,trailingRests:rests) {
      let index = row.lowerBound+symbol.step
      let note = song.playback[index]
      score.drawSymbol(context,symbol:symbol,x:xFor(index),previousX:symbol.tieFromStep.map { xFor(row.lowerBound+$0) },key:song.keySignature,dim:!(selection?.overlaps(index...(row.lowerBound+symbol.lastStep)) ?? true),annotation:symbol.midi.flatMap { annotations[note.id]?[$0] },hands:hands)
     }
     for index in row {
      let note = song.playback[index], x = xFor(index)
      score.drawSharedRest(context,beats:note.restBefore,x:x-slot*0.35)
      if let rest = rests[note.id] { score.drawSharedRest(context,beats:rest,x:x+slot*0.3) }
      if ends.contains(note.id) || index == row.upperBound-1 { score.drawBar(context,x:x+slot/2) }
      context.draw(Text(note.syllable).font(.system(size:11)),at:CGPoint(x:x,y:size.height-20))
     }
    }
    .frame(height:(score.height-12)*sheetScale)
    .accessibilityHidden(true)
    .overlay(alignment:.topLeading) {
     HStack(spacing:0) {
      Color.clear.frame(width:100*sheetScale).allowsHitTesting(false)
      ForEach(row,id:\.self) { index in
       Button { onRestart(index) } label: {
        Color.clear.contentShape(Rectangle())
       }.buttonStyle(.plain)
        .disabled(!(selection?.contains(index) ?? true))
        .accessibilityLabel("Step \(index+1): \(song.playback[index].tones.map { Key(midi:$0.midi).practiceName(in:song.keySignature) }.joined(separator:", "))")
        .accessibilityValue(index == position ? "Current note" : "")
        .accessibilityHint("Restart following from this note")
      }
      Color.clear.frame(width:14*sheetScale).allowsHitTesting(false)
     }
    }
   }
  }
  .padding(.horizontal,8).padding(.bottom,12)
  .background(theme.paper,in:RoundedRectangle(cornerRadius:18))
  .background(GeometryReader { geometry in
   Color.clear.onAppear { pageWidth = geometry.size.width-16 }
    .onChange(of:geometry.size.width) { _, width in pageWidth = width-16 }
  })
 }
}


private struct SongPracticeModePicker: View {
 @Environment(\.pianoTheme) private var theme
 @Binding var selection: SongPracticeMode
 private func details(_ mode: SongPracticeMode) -> (String,String) {
  switch mode {
  case .listenAndPlay: return ("speaker.wave.2.fill","Hear a demo, then play your turn")
  case .practiceOnly: return ("pianokeys","Check your notes as you practice")
  case .followSheet: return ("music.note.list","Follow the full sheet without grading")
  }
 }
 var body: some View {
  VStack(alignment:.leading,spacing:10) {
   Label("Practice mode",systemImage:"slider.horizontal.3").font(.headline)
   ForEach(SongPracticeMode.allCases,id:\.self) { mode in
    let selected = selection == mode
    let detail = details(mode)
    Button { selection = mode } label: {
     HStack(spacing:12) {
      Image(systemName:detail.0).font(.title3).frame(width:28)
      VStack(alignment:.leading,spacing:3) {
       Text(mode.rawValue).font(.headline)
       Text(detail.1).font(.caption).foregroundStyle(theme.secondaryText)
      }
      Spacer(minLength:4)
      Image(systemName:selected ? "checkmark.circle.fill" : "circle").font(.title3)
     }
     .foregroundStyle(theme.accent).padding(12).frame(maxWidth:.infinity,alignment:.leading)
     .background(selected ? theme.wash : theme.surface,in:RoundedRectangle(cornerRadius:theme.radius))
     .overlay(RoundedRectangle(cornerRadius:theme.radius).stroke(selected ? theme.accent : theme.border,lineWidth:selected ? 2 : 1))
    }.buttonStyle(.plain)
     .accessibilityAddTraits(selected ? [.isSelected] : [])
   }
  }.padding(14).background(theme.surface,in:RoundedRectangle(cornerRadius:theme.radius))
 }
}
