import SwiftUI

struct SongsView: View {
 @EnvironmentObject var session: Session
 @EnvironmentObject var audio: Listener
 @Environment(\.scenePhase) private var scenePhase
 private let song = PracticeSong.christmas
 @State private var practice = SongPractice(notes: PracticeSong.christmas.playback)
 @State private var showScore = true
 @State private var requestingAudio = false
 @State private var visible = false
 var body: some View {
  NavigationStack {
   ScrollViewReader { reader in
    ScrollView {
     VStack(alignment: .leading, spacing: 18) {
      Text(song.title).font(.title.bold())
      Text("Your first sheet · Right-hand melody").font(.subheadline).foregroundStyle(.secondary)
      Text("G major · 3/4 · Opening section repeats once").font(.caption).foregroundStyle(.secondary)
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
      if practice.status == .finished {
       Label("Song complete! Well played!", systemImage: "star.fill").font(.title2.bold()).foregroundStyle(.green)
      } else if let note = practice.current {
       VStack(alignment: .leading, spacing: 8) {
        Text(practice.status == .ready ? "First note" : "Play this note").font(.headline)
        HStack(alignment: .top) {
         VStack {
          Text(Key(midi: note.midi).practiceName).font(.title2.bold()).foregroundStyle(.indigo)
          Text("Expected").font(.caption)
         }.frame(maxWidth: .infinity)
         if let wrong = practice.wrongMidi {
          VStack {
           Text(Key(midi: wrong).practiceName).font(.title2.bold()).foregroundStyle(.red)
           Label("Heard — try again", systemImage: "xmark.circle.fill").font(.caption).foregroundStyle(.red)
          }.frame(maxWidth: .infinity)
         }
        }
        NoteComparison(expected: note.midi, wrong: practice.wrongMidi).frame(height: 180)
        Text(practice.waitingForRelease ? "Release the key, then play the highlighted note." : "Play the highlighted note. A wrong note will not move the song forward.")
         .font(.callout).foregroundStyle(.secondary)
       }.padding().background(.indigo.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
      }
      ProgressView(value: Double(practice.position), total: Double(song.playback.count))
      Text("\(practice.position) of \(song.playback.count) notes completed\(practice.position >= 30 && practice.position < 60 ? " · Repeat of opening" : "")").font(.caption).monospacedDigit()
      ListenView(showsButton: false)
      Text("Practice one hand and one note at a time. Release between notes, including repeats. This mode waits for you; rhythm and printed rests are not timed.").font(.caption).foregroundStyle(.secondary)
      DisclosureGroup("Recreated melody score", isExpanded: $showScore) {
       VStack(spacing: 16) {
        ForEach(song.measures) { measure in
         VStack(alignment: .leading, spacing: 4) {
          HStack {
           Text(measure.id == 0 ? "Pickup" : "Bar \(measure.id)").font(.caption.bold())
           Spacer()
           if measure.id == 8 { Text("Repeat opening once ↩").font(.caption) }
          }.foregroundStyle(.secondary)
          MeasureView(measure: measure, activeID: practice.current?.id, completed: practice.status == .finished)
           .frame(height: 165)
         }.padding(10).background(Color.secondary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
          .id(measure.id)
        }
       }.padding(.top)
      }
      Text("Manually transcribed from your photo for this first song. The left-hand accompaniment and automatic photo recognition are not included yet.").font(.caption).foregroundStyle(.secondary)
     }.padding().padding(.bottom, 30)
    }
    .toolbar {
     if let note = practice.current, showScore {
      Button("Find note", systemImage: "scope") {
       if let measure = song.measures.first(where: { $0.notes.contains { $0.id == note.id } }) {
        withAnimation { reader.scrollTo(measure.id, anchor: .center) }
       }
      }
     }
    }
   }.navigationTitle("Songs").navigationBarTitleDisplayMode(.inline)
  }
  .onChange(of: audio.frame) { _, _ in
   if practice.hear(audio.hz, quiet: audio.quiet, tuning: session.tuning), practice.status == .finished { audio.stop() }
  }
  .onChange(of: audio.listening) { _, listening in if !listening && !requestingAudio { practice.pause() } }
  .onChange(of: scenePhase) { _, value in
   if value == .background { practice = SongPractice(notes: song.playback) }
  }
  .onAppear {
   visible = true
   #if DEBUG
   if CommandLine.arguments.contains("--preview-wrong-song-note") {
    practice.start()
    for _ in 0..<3 { practice.hear(Key(midi: 64).hz, quiet: false, tuning: [:]) }
   }
   #endif
  }
  .onDisappear { visible = false; practice.pause(); audio.stop() }
 }
 private func start() {
  requestingAudio = true; audio.stop(); practice.start()
  beginListening()
 }
 private func resume() {
  requestingAudio = true; practice.resume()
  beginListening()
 }
 private func beginListening() {
  Task {
   guard visible else { requestingAudio = false; return }
   await audio.start()
   requestingAudio = false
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

private struct MeasureView: View {
 let measure: SheetMeasure
 let activeID: Int?
 let completed: Bool
 var body: some View {
  Canvas { context, size in
   let bottom = 106.0
   ScoreInk.staff(context, width: size.width, bottom: bottom)
   let available = size.width - 100
   let slots = Double(measure.notes.count + (measure.rest > 0 ? 1 : 0))
   for (index,note) in measure.notes.enumerated() {
    let x = 82 + available * (Double(index)+0.4) / max(1,slots)
    let active = note.id == activeID
    if active { context.fill(Path(roundedRect: CGRect(x:x-20,y:25,width:40,height:116), cornerRadius: 8), with: .color(.orange.opacity(0.2))) }
    ScoreInk.note(context, midi: note.midi, x: x, bottom: bottom, beats: note.beats, color: active ? .indigo : (completed ? .green : .primary))
    context.draw(Text(note.syllable).font(.system(size: 11)), at: CGPoint(x:x,y:133))
    context.draw(Text(Key(midi: note.midi).solfege).font(.system(size: 10)).foregroundColor(.secondary), at: CGPoint(x:x,y:151))
   }
   if measure.rest > 0 {
    context.draw(Text("𝄽").font(.system(size: 30)), at: CGPoint(x:size.width-28,y:bottom-30))
   }
   var end = Path(); end.move(to: CGPoint(x:size.width-8,y:bottom-60)); end.addLine(to: CGPoint(x:size.width-8,y:bottom))
   context.stroke(end, with: .color(.primary), lineWidth: measure.id == 8 || measure.id == 17 ? 3 : 1)
  }
  .accessibilityLabel(measure.notes.map { Key(midi: $0.midi).practiceName }.joined(separator: ", "))
 }
}
private struct NoteComparison: View {
 let expected: Int
 let wrong: Int?
 var body: some View {
  Canvas { original, size in
   let bottom = 120.0
   let ys = [ScoreInk.y(expected, bottom: bottom)] + (wrong.map { [ScoreInk.y($0, bottom: bottom)] } ?? [])
   let top = min(0, (ys.min() ?? 0) - 45)
   let end = max(175, (ys.max() ?? 0) + 25)
   let scale = min(1, size.height / (end-top))
   var context = original
   context.translateBy(x: 0, y: -top*scale)
   context.scaleBy(x: 1, y: scale)
   ScoreInk.staff(context, width: size.width, bottom: bottom)
   ScoreInk.note(context, midi: expected, x: size.width*(wrong == nil ? 0.55 : 0.42), bottom: bottom, beats: 1, color: .indigo)
   if let wrong {
    ScoreInk.note(context, midi: wrong, x: size.width*0.78, bottom: bottom, beats: 1, color: .red, forceAccidental: true)
   }
  }.accessibilityLabel("Expected \(Key(midi: expected).practiceName)\(wrong.map { ", heard \(Key(midi: $0).practiceName), incorrect" } ?? "")")
 }
}
