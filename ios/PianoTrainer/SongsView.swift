import SwiftUI

struct SongsView: View {
 @EnvironmentObject var session: Session
 @EnvironmentObject var audio: Listener
 @Environment(\.scenePhase) private var scenePhase
 private let song = PracticeSong.christmas
 @State private var practice = SongPractice(notes: PracticeSong.christmas.playback)
 @State private var requestingAudio = false
 @State private var visible = false
 @State private var showMicrophone = false
 var body: some View {
  NavigationStack {
   ScrollView {
    VStack(alignment: .leading, spacing: 16) {
     Text(song.title).font(.title2.bold())
     Text("Right-hand melody · G major · 3/4").font(.caption).foregroundStyle(.secondary)
     HStack {
      if practice.status == .playing {
       Button("Pause", systemImage: "pause.fill") { practice.pause(); audio.stop() }
      } else if practice.status == .paused {
       Button("Resume", systemImage: "play.fill") { resume() }
      } else {
       Button(practice.status == .finished ? "Play again" : "Start song", systemImage: "play.fill") { start() }
      }
      Spacer()
      if practice.status != .ready {
       Button("Restart", systemImage: "arrow.counterclockwise") { start() }
      }
     }.buttonStyle(.borderedProminent).controlSize(.large).disabled(requestingAudio)
     ContinuousSongStaff(song: song, position: practice.position, wrong: practice.wrongMidi)
     if practice.status == .finished {
      Label("Song complete! Well played!", systemImage: "star.fill").foregroundStyle(.green).font(.headline)
     } else if let note = practice.current {
      HStack(alignment: .top) {
       Label("Play \(Key(midi: note.midi).practiceName)", systemImage: "music.note").foregroundStyle(.indigo)
       Spacer()
       if let wrong = practice.wrongMidi {
        Label("Heard \(Key(midi: wrong).practiceName)", systemImage: "xmark.circle.fill").foregroundStyle(.red)
       }
      }.font(.headline)
     }
     ProgressView(value: Double(practice.position), total: Double(song.playback.count))
     Text("\(practice.position) of \(song.playback.count) notes completed\(practice.position >= 30 && practice.position < 60 ? " · Opening repeat" : "")").font(.caption).monospacedDigit()
     Text("Follow the highlighted note. The staff scrolls as you play. Wrong notes appear in red; they do not move the song forward.").font(.callout).foregroundStyle(.secondary)
     DisclosureGroup("Microphone input", isExpanded: $showMicrophone) { ListenView(showsButton: false).padding(.top, 8) }
     Text("Play one note at a time. For repeated notes, release or strike the key again. Rhythm and rests are not timed.").font(.caption).foregroundStyle(.secondary)
    }.padding().padding(.bottom, 30)
   }.navigationTitle("Songs").navigationBarTitleDisplayMode(.inline)
  }
  .onChange(of: audio.frame) { _, _ in
   guard visible else { return }
   if practice.hear(audio.hz, quiet: audio.quiet, tuning: session.tuning, attack: audio.attack), practice.status == .finished { audio.stop() }
  }
  .onChange(of: audio.listening) { _, listening in if !listening && !requestingAudio { practice.pause() } }
  .onChange(of: scenePhase) { _, value in
   if value == .background { practice = SongPractice(notes: song.playback) }
  }
  .onAppear {
   visible = true
   #if DEBUG
   if CommandLine.arguments.contains("--preview-song-progress") {
    practice.start()
    for _ in 0..<34 {
     if let note = practice.current {
      practice.hear(nil, quiet: true, tuning: [:])
      for _ in 0..<Recognition.matchingFrames { practice.hear(Key(midi: note.midi).hz, quiet: false, tuning: [:]) }
     }
    }
   }
   if CommandLine.arguments.contains("--preview-wrong-song-note") {
    if practice.status == .ready { practice.start() }
    practice.hear(nil, quiet: true, tuning: [:])
    let wrong = (practice.current?.midi ?? 62) + 2
    for _ in 0..<3 { practice.hear(Key(midi: wrong).hz, quiet: false, tuning: [:]) }
   }
   #endif
  }
  .onDisappear { visible = false; practice.pause(); audio.stop() }
 }
 private func start() {
  requestingAudio = true; audio.stop(); practice.start(); beginListening()
 }
 private func resume() { requestingAudio = true; practice.resume(); beginListening() }
 private func beginListening() {
  Task {
   guard visible else { requestingAudio = false; return }
   await audio.start(); requestingAudio = false
   if !audio.listening { practice.pause() }
  }
 }
}

// Draw standard treble staff positions, with F-sharp supplied by the G-major
// key signature. Other accidentals are explicit, including a natural F heard.
private enum ScoreInk {
 static let spacing = 15.0
 static func y(_ midi: Int, bottom: Double) -> Double {
  let steps = [0,0,1,1,2,3,3,4,4,5,5,6]
  return bottom - Double((midi / 12 - 1) * 7 + steps[midi % 12] - 30) * spacing / 2
 }
 static func staff(_ context: GraphicsContext, width: Double, bottom: Double, signature: Bool = true) {
  var lines = Path()
  for i in 0..<5 {
   let y = bottom - Double(i)*spacing
   lines.move(to: CGPoint(x: 8, y: y)); lines.addLine(to: CGPoint(x: width-8, y: y))
  }
  context.stroke(lines, with: .color(.secondary.opacity(0.7)), lineWidth: 1)
  context.draw(Text("𝄞").font(.system(size: 58)), at: CGPoint(x: 28, y: bottom-27))
  if signature { context.draw(Text("♯").font(.system(size: 25)), at: CGPoint(x: 55, y: bottom-60)) }
 }
 static func note(_ context: GraphicsContext, midi: Int, x: Double, bottom: Double, beats: Double, color: Color, forceAccidental: Bool = false) {
  let yy = y(midi, bottom: bottom)
  var ledger = Path()
  if yy > bottom { for line in stride(from: bottom+spacing, through: yy+0.1, by: spacing) { ledger.move(to: CGPoint(x:x-14,y:line)); ledger.addLine(to: CGPoint(x:x+14,y:line)) } }
  if yy < bottom-4*spacing { for line in stride(from: bottom-5*spacing, through: yy-0.1, by: -spacing) { ledger.move(to: CGPoint(x:x-14,y:line)); ledger.addLine(to: CGPoint(x:x+14,y:line)) } }
  context.stroke(ledger, with: .color(color), lineWidth: 1)
  let ellipse = Path(ellipseIn: CGRect(x:x-10,y:yy-6.5,width:20,height:13))
  if beats >= 2 { context.stroke(ellipse, with: .color(color), lineWidth: 2) }
  else { context.fill(ellipse, with: .color(color)) }
  let down = midi >= 71
  let stemX = x + (down ? -9 : 9), end = yy + (down ? 38 : -38)
  var stem = Path(); stem.move(to: CGPoint(x:stemX,y:yy)); stem.addLine(to: CGPoint(x:stemX,y:end))
  context.stroke(stem, with: .color(color), lineWidth: 1.5)
  if beats == 0.5 {
   var flag = Path(); flag.move(to: CGPoint(x:stemX,y:end))
   flag.addQuadCurve(to: CGPoint(x:stemX+10,y:end+(down ? -21 : 21)), control: CGPoint(x:stemX+22,y:end+(down ? -7 : 7)))
   context.stroke(flag, with: .color(color), lineWidth: 2)
  }
  let accidental: String? = midi % 12 == 5 ? "♮" : ([1,3,8,10].contains(midi % 12) || (forceAccidental && midi % 12 == 6) ? "♯" : nil)
  if let accidental { context.draw(Text(accidental).font(.system(size: 22)).foregroundColor(color), at: CGPoint(x:x-22,y:yy)) }
 }
}

private struct ContinuousSongStaff: View {
 let song: PracticeSong
 let position: Int
 let wrong: Int?
 private let slot = 110.0
 private let header = 92.0
 private var bottom: Double { 136 - min(0, wrong.map { ScoreInk.y($0, bottom: 136) - 48 } ?? 0) }
 private var height: Double { max(220, wrong.map { ScoreInk.y($0, bottom: bottom) + 45 } ?? 220) }
 var body: some View {
  GeometryReader { geometry in
   ScrollViewReader { reader in
    ScrollView(.horizontal) {
     ZStack(alignment: .topLeading) {
      Canvas { context, size in
       ScoreInk.staff(context, width: size.width, bottom: bottom)
       context.draw(Text("3\n4").font(.system(size: 19, weight: .semibold)), at: CGPoint(x:76,y:bottom-30))
       let ends = Set(song.measures.compactMap { $0.notes.last?.id })
       let rests = Set(song.measures.filter { $0.rest > 0 }.compactMap { $0.notes.last?.id })
       for (index,note) in song.playback.enumerated() {
        let x = header + Double(index)*slot + 28
        let active = index == position
        if active {
         context.fill(Path(roundedRect: CGRect(x:x-24,y:bottom-100,width:48,height:143), cornerRadius: 9), with: .color(.orange.opacity(0.20)))
        }
        ScoreInk.note(context, midi: note.midi, x: x, bottom: bottom, beats: note.beats, color: index < position ? .green : (active ? .indigo : .primary))
        context.draw(Text(note.syllable).font(.system(size: 12)), at: CGPoint(x:x,y:bottom+32))
        context.draw(Text(Key(midi: note.midi).practiceName).font(.system(size: 11)).foregroundColor(active ? .indigo : .secondary), at: CGPoint(x:x,y:bottom+50))
        if ends.contains(note.id) {
         var bar = Path(); bar.move(to: CGPoint(x:x+72,y:bottom-60)); bar.addLine(to: CGPoint(x:x+72,y:bottom))
         context.stroke(bar, with: .color(.secondary), lineWidth: 1)
        }
        if rests.contains(note.id) {
         context.draw(Text("𝄽").font(.system(size:28)), at: CGPoint(x:x+50,y:bottom-30))
        }
        if active, let wrong {
         ScoreInk.note(context, midi: wrong, x: x+43, bottom: bottom, beats: 1, color: .red, forceAccidental: true)
        }
       }
      }
      HStack(spacing: 0) {
       Color.clear.frame(width: header).id("song-start")
       ForEach(song.playback.indices, id: \.self) { index in
        Color.clear.frame(width: slot, height: height).id(index)
         .accessibilityLabel("\(index+1): \(Key(midi: song.playback[index].midi).practiceName)\(index == position ? ", play this note" : "")")
       }
       Color.clear.frame(width: geometry.size.width*0.7)
      }
     }.frame(width: header+Double(song.playback.count)*slot+geometry.size.width*0.7, height: height)
    }
    .onAppear {
     if position == 0 { reader.scrollTo("song-start", anchor: .leading) }
     else { reader.scrollTo(min(position,song.playback.count-1), anchor: UnitPoint(x:0.25,y:0.5)) }
    }
    .onChange(of: position) { _, value in
     withAnimation(.easeInOut(duration:0.22)) {
      if value == 0 { reader.scrollTo("song-start", anchor: .leading) }
      else { reader.scrollTo(min(value,song.playback.count-1), anchor: UnitPoint(x:0.25,y:0.5)) }
     }
    }
   }
  }.frame(height: height).background(.indigo.opacity(0.035), in: RoundedRectangle(cornerRadius: 14))
 }
}
