import SwiftUI
import AVFoundation

struct Key: Identifiable, Equatable {
 let midi: Int
 var id: Int { midi }
 var name: String { ["C","C♯","D","D♯","E","F","F♯","G","G♯","A","A♯","B"][midi % 12] + "\(midi / 12 - 1)" }
 var solfege: String { ["do","do♯","re","re♯","mi","fa","fa♯","sol","sol♯","la","la♯","si"][midi % 12] }
 var practiceName: String { "\(solfege) \(midi / 12 - 1)" }
 func solfege(in key: SongKey) -> String { key == .fMajor && midi % 12 == 10 ? "si♭" : solfege }
 func practiceName(in key: SongKey) -> String { "\(solfege(in:key)) \(midi/12-1)" }
 var hz: Double { 440 * pow(2, Double(midi - 69) / 12) }
 var black: Bool { [1,3,6,8,10].contains(midi % 12) }
}

@MainActor final class Session: ObservableObject {
 @Published var low = 48 { didSet { persist() } }
 @Published var high = 84 { didSet { persist() } }
 @Published var tuning: [Int: Double] = [:] { didSet { persist() } }
 @Published var stars = 0
 @Published var calibrationError: String?
 private let store = CalibrationStore.local
 private var canSave = false
 init() {
  do {
   if let saved = try store.load() { low = saved.low; high = saved.high; tuning = saved.tuning }
   canSave = true
  } catch { calibrationError = "Saved calibration could not be opened. Standard tuning is in use. Reset calibration to replace the saved file." }
 }
 var keys: [Key] { (low...max(low,high)).map { Key(midi: $0) } }
 func clear() { canSave = true; tuning = [:]; stars = 0 }
 private func persist() {
  guard canSave, low <= high else { return }
  do { try store.save(.init(low:low,high:high,tuning:tuning)); calibrationError = nil }
  catch { calibrationError = "Calibration could not be saved. It will work for this session: \(error.localizedDescription)" }
 }

}


@MainActor final class Listener: ObservableObject {
 @Published var pitches: Set<Int>?
 @Published var hz: Double?
 @Published var frame = 0
 @Published var quiet = true
 @Published var attack = false
 @Published var inputDB = -80.0
 @Published var receivedAudio = false
 @Published var inputName = ""
 @Published var listening = false
 @Published var message = "Play one key at a time, then release it."
 private var engine: AVAudioEngine?
 private var token = UUID()
 private var starting = false
 private let analysis: OperationQueue = { let q = OperationQueue(); q.maxConcurrentOperationCount = 1; q.qualityOfService = .userInitiated; return q }()
 private var observer: NSObjectProtocol?
 init() {
  observer = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] _ in
   Task { @MainActor in self?.stop(); self?.message = "Audio interrupted. Start listening to resume." }
  }
 }
 func start(songRecognition: Bool = false,tuning: [Int:Double] = [:]) async {
  guard !listening && !starting else { return }
  starting = true; let id = UUID(); token = id
  let allowed = await AVAudioApplication.requestRecordPermission()
  guard token == id else { return }
  starting = false
  guard allowed else { message = "Enable microphone access in Settings → Privacy & Security → Microphone."; return }
  do {
   let session = AVAudioSession.sharedInstance()
   try session.setCategory(.record, mode: .measurement)
   try session.setActive(true)
   inputName = session.currentRoute.inputs.map(\.portName).joined(separator: ", ")
   receivedAudio = false; inputDB = -80
   let e = AVAudioEngine(); engine = e
   let input = e.inputNode, format = e.inputNode.outputFormat(forBus: 0)
   guard format.sampleRate > 0 else { stop(); message = "No microphone input available."; return }
   let queue = analysis
   var window = PitchWindow()
   var chordWindow = PitchWindow(size:PianoChord.windowSize)
   var onset = NoteAttack()
   var pendingAttack = false
   input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
    guard let channel = buffer.floatChannelData?[0] else { return }
    let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    let rate = buffer.format.sampleRate
    let rms = Pitch.rms(samples)
    // Meter updates independently of pitch analysis, even for short buffers
    // or sound that cannot be identified as a musical note.
    Task { @MainActor in
     guard let self, self.token == id, self.listening else { return }
     self.inputDB = Pitch.decibels(rms); self.receivedAudio = true
    }
    queue.addOperation {
    pendingAttack = onset.update(rms: rms, duration: Double(samples.count)/rate) || pendingAttack
    let chordSamples = songRecognition ? chordWindow.append(samples,rate:rate) : nil
    guard let samples = window.append(samples, rate: rate) else { return }
    guard queue.operationCount <= 1 else { return }
    let pitches = chordSamples.map { PianoChord.detect($0,rate:rate,tuning:tuning) }
    // Once the spectral path hears keys, a second monophonic search adds
    // latency without helping a chord. Keep it as a fallback for weak input.
    let value = pitches?.isEmpty == false ? nil : Pitch.detect(samples,rate:rate)
    let freshAttack = pendingAttack && (value != nil || pitches?.isEmpty == false)
    if freshAttack || rms < Recognition.minimumRMS { pendingAttack = false }
    Task { @MainActor in guard let self, self.token == id, self.listening else { return }; self.hz = value; self.pitches = pitches; self.quiet = rms < Recognition.minimumRMS; self.attack = freshAttack; self.frame += 1 }
    }
   }
   try e.start(); listening = true; message = songRecognition ? "Listening for piano notes. You can play both hands together or roll the keys." : "Listening. Play one key, then release it."
  } catch { stop(); message = "Microphone could not start: \(error.localizedDescription)" }
 }
 func stop() {
  token = UUID(); starting = false
  engine?.stop(); engine?.inputNode.removeTap(onBus: 0); engine = nil
  listening = false; hz = nil; pitches = nil; inputDB = -80; receivedAudio = false; quiet = true; attack = false
  try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
 }
}

@main struct PianoTrainerApp: App {
 @StateObject private var session = Session()
 @StateObject private var audio = Listener()
 @Environment(\.scenePhase) private var phase
 var body: some Scene {
  WindowGroup {
   RootView().environmentObject(session).environmentObject(audio)
    .onChange(of: phase) { _, value in
     // The microphone permission prompt temporarily makes the scene inactive.
     // Do not cancel the pending start request while the parent answers it.
     if value == .background { audio.stop(); session.stars = 0 }
    }
  }
 }
}
struct RootView: View {
 @EnvironmentObject var audio: Listener
 @Environment(\.accessibilityReduceMotion) private var reduceMotion
 @AppStorage("piano.theme") private var themeRaw = PianoTheme.kids.rawValue
 @State private var previewTheme: PianoTheme?
 @State private var tab = 0
 private var theme: PianoTheme { previewTheme ?? PianoTheme(rawValue:themeRaw) ?? .kids }
 private var themeSelection: Binding<PianoTheme> {
  Binding(get:{theme},set:{ value in
   if previewTheme != nil { previewTheme = value } else { themeRaw = value.rawValue }
  })
 }
 init() {
  #if DEBUG
  let args = CommandLine.arguments
  _tab = State(initialValue:args.contains("--preview-appearance") ? 3 : (args.contains("--preview-calibration") ? 2 : (args.contains("--preview-songs") ? 1 : 0)))
  _previewTheme = State(initialValue:args.contains("--theme-classic") ? .classic : (args.contains("--theme-kids") ? .kids : nil))
  #endif
 }
 var body: some View {
  TabView(selection:$tab) {
   GameView().tabItem { Label("Games",systemImage:"music.note") }.tag(0)
   SongsView().tabItem { Label("Songs",systemImage:"music.note.list") }.tag(1)
   CalibrationView().tabItem { Label("Calibration",systemImage:"pianokeys") }.tag(2)
   AppearanceView(selection:themeSelection).tabItem { Label("Style",systemImage:"paintpalette") }.tag(3)
  }.environment(\.pianoTheme,theme).tint(theme.accent)
   .toolbarBackground(theme.surface,for:.tabBar).toolbarBackground(.visible,for:.tabBar)
   .animation(reduceMotion ? nil : .easeInOut(duration:0.2),value:theme)
   .onChange(of:tab) { _, _ in audio.stop() }
   .onAppear {
    #if DEBUG
    if CommandLine.arguments.contains("--verify-screen-awake") { PianoScreenAwake.verify() }
    #endif
   }
 }
}
struct ListenView: View {
 @Environment(\.pianoTheme) private var theme
 var showsButton = true
 var compact = false
 @EnvironmentObject var audio: Listener
 var body: some View {
  VStack(spacing: 12) {
   if !compact || !audio.listening { Text(audio.message).font(.callout).foregroundStyle(.secondary) }
   if showsButton {
   Button(audio.listening ? "Stop listening" : "Start listening") {
    if audio.listening { audio.stop() } else { Task { await audio.start() } }
   }.buttonStyle(PianoPrimaryButton()).controlSize(.large)
   }
   VStack(alignment: .leading, spacing: 8) {
    HStack {
     Label("Microphone input", systemImage: audio.listening ? "mic.fill" : "mic.slash")
     Spacer()
     Text(audio.listening && audio.receivedAudio ? "\(Int(audio.inputDB)) dB" : "—").monospacedDigit()
    }.font(.caption)
    GeometryReader { geometry in
     ZStack(alignment: .leading) {
      Capsule().fill(Color.secondary.opacity(0.15))
      Capsule().fill(audio.inputDB > -6 ? Color.orange : Color.green)
       .frame(width: geometry.size.width * (audio.listening ? (audio.inputDB + 80) / 80 : 0))
     }
    }.frame(height: 14)
     .animation(.linear(duration: 0.1), value: audio.inputDB)
     .accessibilityLabel("Microphone level")
     .accessibilityValue(audio.listening ? "\(Int(audio.inputDB)) decibels" : "Off")
    if !compact { Text(inputStatus).font(.caption).foregroundStyle(.secondary) }
    if !compact && audio.listening && !audio.inputName.isEmpty {
     Text("Input: \(audio.inputName)").font(.caption2).foregroundStyle(.secondary)
    }
   }.padding().background(theme.wash.opacity(0.6),in:RoundedRectangle(cornerRadius:theme == .kids ? 18 : 10))
   if let pitches = audio.pitches, !pitches.isEmpty {
    Text("Heard " + pitches.sorted().map { Key(midi:$0).practiceName }.joined(separator:" + ")).monospacedDigit()
   } else if let hz = audio.hz {
    let midi = max(21,min(108,Int((69 + 12*log2(hz/440)).rounded())))
    Text("Heard \(Key(midi: midi).practiceName) · \(Int(hz)) Hz").monospacedDigit()
   } else { Text("Waiting for a clear note").foregroundStyle(.secondary) }
  }
 }
 private var inputStatus: String {
  if !audio.listening { return showsButton ? "Microphone is off. Tap Start listening." : "Microphone is off. Start or resume the song." }
  if !audio.receivedAudio { return "Waiting for microphone audio… If this persists, stop and start listening again." }
  if audio.pitches?.isEmpty == false { return "Piano notes detected — the microphone is working." }
  if audio.hz != nil { return "Note detected — the microphone is working." }
  if audio.inputDB < Pitch.decibels(Recognition.minimumRMS) { return "Input is quiet. Move the iPhone closer to the piano." }
  return "Sound is reaching the microphone. Play one clear piano note and let it ring."
 }
}
struct Keyboard: View {
 @Environment(\.pianoTheme) private var theme
 let keys: [Key]
 let target: Int
 private var white: [Key] { keys.filter { !$0.black } }
 private var black: [Key] { keys.filter(\.black) }
 private var lead: Double { keys.first?.black == true ? 16 : 0 }
 private var tail: Double { keys.last?.black == true ? 16 : 0 }
 var body: some View {
  ScrollViewReader { proxy in
   ScrollView(.horizontal) {
    ZStack(alignment:.topLeading) {
     HStack(spacing:0) { ForEach(white) { key in keyView(key,width:42,height:140).id(key.midi) } }.offset(x:lead)
     ForEach(black) { key in
      keyView(key,width:26,height:90)
       .position(x:lead+Double(white.filter { $0.midi < key.midi }.count)*42,y:45).id(key.midi)
     }
    }.frame(width:lead+Double(white.count)*42+tail,height:144,alignment:.topLeading).padding(.vertical,4)
   }.onAppear { proxy.scrollTo(target,anchor:.center) }
    .onChange(of:target) { _, value in withAnimation { proxy.scrollTo(value,anchor:.center) } }
  }
 }
 private func keyView(_ key: Key,width: Double,height: Double) -> some View {
  let selected = key.midi == target
  return VStack(spacing:3) {
   Spacer(minLength:0)
   Text(key.solfege).font(.system(size:key.black ? 9 : 11,weight:.semibold,design:theme.bodyDesign))
   Text("\(key.midi/12-1)").font(.system(size:9,design:theme.bodyDesign))
  }.padding(.bottom,8).frame(width:width,height:height)
   .background(selected ? theme.highlight : (key.black ? .black : .white),in:RoundedRectangle(cornerRadius:5))
   .foregroundStyle(key.black && !selected ? .white : .black)
   .overlay(RoundedRectangle(cornerRadius:5).stroke(selected ? theme.accent : .gray.opacity(0.5),lineWidth:selected ? 2 : 1))
   .accessibilityLabel("\(key.practiceName)\(selected ? ", press this key" : "")")
 }
}
struct CalibrationView: View {
 @Environment(\.pianoTheme) private var theme
 @EnvironmentObject var session: Session
 @EnvironmentObject var audio: Listener
 private var octaves: Int { max(1,min(7,(session.high-session.low)/12)) }
 @State private var active = false
 @State private var visible = false
 @State private var index = 0
 @State private var readings: [Double] = []
 @State private var release = false
 @State private var feedback = "Choose the range of your piano."
 var target: Key { session.keys[min(index,session.keys.count-1)] }
 var body: some View {
  NavigationStack {
   ScrollView {
    VStack(alignment: .leading, spacing: 22) {
     PianoPageHeading(eyebrow:theme == .kids ? "MEET YOUR PIANO" : "PIANO SETUP",title:theme == .kids ? "Hello, piano!" : "Know your instrument",subtitle:"Match the app to your piano, one key at a time.")
     if !active {
      VStack(alignment:.leading,spacing:16) {
       Text("Choose your keyboard").font(.headline)
      Stepper("Octaves: \(octaves)", value: Binding(get:{ octaves },set:{ session.high = min(108,session.low+$0*12) }), in: 1...7)
      Picker("Lowest key", selection: $session.low) {
       ForEach(21...96, id: \.self) { Text(Key(midi: $0).practiceName).tag($0) }
      }.onChange(of: session.low) { _, n in if session.high < n { session.high = n } }
      Picker("Highest key", selection: $session.high) {
       ForEach(session.low...108, id: \.self) { Text(Key(midi: $0).practiceName).tag($0) }
      }
      Button("Full 88-key piano (la 0–do 8)") { session.low = 21; session.high = 108 }
      Text("Confirm the end keys: octave count alone does not determine your piano’s range.").font(.caption)
      Button("Begin calibration") { index = 0; readings = []; release = false; active = true; feedback = "Press the highlighted key." }.buttonStyle(PianoPrimaryButton())
      }.pianoCard()
     } else {
      VStack(alignment:.leading,spacing:16) {
      ProgressView(value: Double(index), total: Double(session.keys.count))
      Text("Key \(index+1) of \(session.keys.count) · Press \(target.practiceName)").font(.title2.bold())
      Keyboard(keys: session.keys, target: target.midi)
      HStack {
       Button("Back") { index = max(0,index-1); readings = []; release = true }.disabled(index == 0)
       Spacer()
       Button("Skip") { advance() }
       Button("Finish") { active = false; audio.stop() }
      }
      ListenView()
      }.pianoCard()
     }
     PianoStatus(text:feedback,symbol:"pianokeys")
     Text("Calibration is saved on this iPhone and used in Games and Songs. \(session.keys.filter { session.tuning[$0.midi] != nil }.count) of \(session.keys.count) keys calibrated. Other keys use standard tuning.").font(.callout)
     if let error = session.calibrationError { Text(error).font(.callout).foregroundStyle(.red) }
     Button("Reset saved calibration", role: .destructive) { active = false; audio.stop(); session.clear(); feedback = "Calibration reset. Standard tuning is in use." }
    }.padding()
   }.pianoScreen().navigationTitle("Calibration").navigationBarTitleDisplayMode(.inline)
  }.onChange(of: audio.frame) { _, _ in
   let hz = audio.hz
   guard active && visible else { return }
   guard !audio.quiet else { readings = []; release = false; return }
   guard let hz else { readings = []; if audio.quiet { release = false }; return }
   if release {
    if audio.attack || abs(1200*log2(hz/target.hz)) < 80 { release = false }
    else { feedback = "Press the next highlighted key."; return }
   }
   guard abs(1200*log2(hz/target.hz)) < 80 else { readings = []; feedback = "Try the highlighted key: \(target.practiceName)."; return }
   readings.append(hz)
   if readings.count >= 3 {
    let values = Array(readings.suffix(3)), mean = readings.suffix(3).reduce(0,+)/3
    guard values.allSatisfy({ abs(1200*log2($0/mean)) < 35 }) else { return }
    session.tuning[target.midi] = mean; advance()
   }
  }.onAppear {
   visible = true
   #if DEBUG
   if CommandLine.arguments.contains("--preview-calibration-active") { index = min(12,session.keys.count-1); active = true; feedback = "Press the highlighted key." }
   #endif
  }
  .onDisappear { visible = false; audio.stop(); readings = []; release = true }
  .pianoKeepsScreenAwake(visible && active && audio.listening)
 }
 func advance() {
  readings = []; release = true
  if index+1 < session.keys.count { index += 1; feedback = "Release, then play the next highlighted key." }
  else { active = false; audio.stop(); feedback = "Finished! Try Find the Note." }
 }
}
struct GameView: View {
 @Environment(\.pianoTheme) private var theme
 @EnvironmentObject var session: Session
 @EnvironmentObject var audio: Listener
 @State private var target = Key(midi: 60)
 @State private var visible = false
 @State private var stable = 0
 @State private var waitingForAttack = false
 @State private var acceptedMidi: Int?
 @State private var feedback = "Play the note on the staff."
 var body: some View {
  NavigationStack {
   ScrollView {
    VStack(spacing: 24) {
     PianoPageHeading(eyebrow:theme == .kids ? "MUSIC PLAYTIME" : "NOTE STUDY",title:theme == .kids ? "Find the note!" : "Learn the keys",subtitle:theme == .kids ? "Match a note. Collect a star." : "Build confidence at the keyboard.")
     HStack(spacing:12) {
      Button(audio.listening ? "Stop listening" : "Start listening",systemImage:audio.listening ? "mic.slash" : "mic.fill") {
       if audio.listening { audio.stop() } else { Task { await audio.start() } }
      }.buttonStyle(PianoPrimaryButton()).disabled(!session.keys.contains { !$0.black && (60...79).contains($0.midi) })
      Spacer(minLength:0)
      Button("Next note",systemImage:"arrow.right") { next() }.buttonStyle(.bordered).controlSize(.large)
     }
     VStack(spacing:16) {
      HStack {
       Text("NEXT NOTE").font(.caption.bold()).tracking(1.5).foregroundStyle(.secondary)
       Spacer()
       Label("\(session.stars) \(theme == .kids ? (session.stars == 1 ? "star" : "stars") : "correct")",systemImage:theme == .kids ? "star.fill" : "checkmark.circle.fill")
        .font(.caption.bold()).foregroundStyle(theme.accent).padding(.horizontal,12).padding(.vertical,8).background(theme.wash,in:Capsule())
      }
      Staff(key:target).frame(height:220)
      Text("\(target.solfege) · \(target.name)").font(theme.title).foregroundStyle(theme.accent)
     }.pianoCard()
     PianoStatus(text:feedback,symbol:theme == .kids ? "sparkles" : "music.note")
     ListenView(showsButton:false,compact:true).pianoCard()
     PianoInfoBox(title:"How to play & tips") {
      Text("Play the displayed note, then release the key. A correct note earns a star and moves to the next note. Use Next note to skip.")
      Text("Calibrate in the Calibration tab if your piano needs tuning adjustments. Saved calibration is used automatically; other keys use standard tuning.")
      Text("If the volume bar stays low, move the iPhone closer to the piano. For microphone access, check Settings → Privacy & Security → Microphone.")
     }
    }.padding()
   }.pianoScreen().navigationTitle("Games").navigationBarTitleDisplayMode(.inline)
  }.pianoKeepsScreenAwake(visible && audio.listening)
   .onAppear { visible = true; waitingForAttack = false; next() }
   .onChange(of: audio.frame) { _, _ in
   guard visible else { return }
   let hz = audio.hz
    if audio.quiet { stable = 0; waitingForAttack = false; return }
    guard let hz else { stable = 0; return }
    let matches = abs(1200*log2(hz/(session.tuning[target.midi] ?? target.hz))) < Recognition.cents
    if waitingForAttack {
     if audio.attack || (matches && acceptedMidi != target.midi) { waitingForAttack = false }
     else { return }
    }
    if matches {
     stable += 1
     if stable >= Recognition.matchingFrames { acceptedMidi = target.midi; session.stars += 1; next(); waitingForAttack = true; feedback = theme == .kids ? "Great job! Play the next note. ⭐" : "Correct. Play the next note." }
    } else { stable = 0; feedback = "Try again — play \(target.practiceName)." }
   }.onDisappear { visible = false; audio.stop(); stable = 0 }
 }
 func next() {
  // Initial game uses the treble range that fits this staff renderer.
  let pool = session.keys.filter { !$0.black && (60...79).contains($0.midi) }
  target = pool.filter { $0 != target }.randomElement() ?? pool.first ?? Key(midi: 60)
  stable = 0; feedback = pool.isEmpty ? "Choose a calibration range including middle C (C4) to G5 for this game." : "Play the note on the staff."
 }
}
struct Staff: View {
 @Environment(\.pianoTheme) private var theme
 let key: Key
 var body: some View {
  Canvas { context, size in
   let bottom = size.height*0.72, spacing = 20.0, x = size.width*0.58
   let steps = [0,0,1,1,2,3,3,4,4,5,5,6]
   let position = (key.midi/12-1)*7 + steps[key.midi%12] - 30
   let y = bottom-Double(position)*spacing/2
   var lines = Path()
   for i in 0..<5 { let yy = bottom-Double(i)*spacing; lines.move(to: CGPoint(x:55,y:yy)); lines.addLine(to: CGPoint(x:size.width-12,y:yy)) }
   if y > bottom { for yy in stride(from: bottom+spacing, through: y+1, by: spacing) { lines.move(to: CGPoint(x:x-22,y:yy)); lines.addLine(to: CGPoint(x:x+22,y:yy)) } }
   if y < bottom-4*spacing { for yy in stride(from: bottom-5*spacing, through: y-1, by: -spacing) { lines.move(to: CGPoint(x:x-22,y:yy)); lines.addLine(to: CGPoint(x:x+22,y:yy)) } }
   context.stroke(lines, with: .color(.secondary), lineWidth: 1.5)
   context.draw(Text("𝄞").font(.system(size:78)), at: CGPoint(x:35,y:bottom-39))
   context.fill(Path(ellipseIn: CGRect(x:x-15,y:y-10,width:30,height:20)), with: .color(theme.accent))
   var stem = Path(); stem.move(to: CGPoint(x:x+14,y:y)); stem.addLine(to: CGPoint(x:x+14,y:y-60))
   context.stroke(stem, with: .color(theme.accent), lineWidth: 2)
  }.accessibilityLabel("Treble staff showing \(key.name)")
 }
}
