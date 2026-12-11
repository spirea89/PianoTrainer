import SwiftUI

private struct SongEditSnapshot {
 let draft: SongDraft
 let selectedID: Int?
}
struct SongEditorView: View {
 @Environment(\.dismiss) private var dismiss
 @Environment(\.scenePhase) private var scenePhase
 @State private var draft: SongDraft
 @State private var selectedID: Int?
 @State private var undo: [SongEditSnapshot] = []
 @State private var redo: [SongEditSnapshot] = []
 @State private var operation = UUID()
 @State private var visible = false
 @State private var showReview = true
 @StateObject private var audition = SongAudioPlayer()
 let tempo: Double
 let articulation: PlaybackArticulation
 let onApply: (PracticeSong) -> Void
 init(initial: SongDraft,tempo: Double,articulation: PlaybackArticulation,onApply: @escaping (PracticeSong) -> Void) {
  _draft = State(initialValue:initial); _selectedID = State(initialValue:initial.notes.first?.id)
  self.tempo = tempo; self.articulation = articulation; self.onApply = onApply
 }
 private var selected: SheetNote? { draft.note(selectedID) }
 var body: some View {
  NavigationStack {
   ScrollView {
    VStack(alignment:.leading,spacing:18) {
     TextField("Song title",text:Binding(get:{draft.title},set:{ value in change { $0.title = value } }))
      .font(.title2.bold()).textFieldStyle(.roundedBorder)
     HStack {
      Picker("Key",selection:Binding(get:{draft.keySignature},set:{ value in change { $0.keySignature = value } })) {
       ForEach(SongKey.allCases,id: \.self) { Text($0.rawValue).tag($0) }
      }
      Picker("Meter",selection:Binding(get:{draft.beatsPerBar},set:{ value in change { $0.beatsPerBar = value } })) {
       Text("2/4").tag(2); Text("3/4").tag(3); Text("4/4").tag(4)
      }
     }.pickerStyle(.menu)
     HStack {
      Button("Undo",systemImage:"arrow.uturn.backward") { restore(backward:true) }.disabled(undo.isEmpty)
      Button("Redo",systemImage:"arrow.uturn.forward") { restore(backward:false) }.disabled(redo.isEmpty)
      Spacer()
      Button(audition.isPlaying || audition.isPreparing ? "Stop" : "Preview",systemImage:audition.isPlaying ? "stop.fill" : "play.fill") { preview() }.disabled(draft.notes.isEmpty)
     }.buttonStyle(.bordered)
     if !draft.reviewNotes.isEmpty {
      DisclosureGroup("Review transcription (\(draft.reviewNotes.count) comments)",isExpanded:$showReview) {
       VStack(alignment:.leading,spacing:8) {
        Text("Compare this draft with the photo before Apply. Recognition may be wrong.").font(.callout.bold())
        ForEach(draft.reviewNotes.indices,id: \.self) { Text("• \(draft.reviewNotes[$0])").font(.callout) }
       }.padding(.top,8)
      }.foregroundStyle(.orange)
     }
     Text("Tap a note on the staff to edit it.").font(.callout).foregroundStyle(.secondary)
     SongEditStaff(draft:draft,selectedID:selectedID) { selectedID = $0 }
     if let note = selected {
      VStack(alignment:.leading,spacing:14) {
       Text("Selected: \(Key(midi:note.midi).practiceName(in:draft.keySignature))").font(.headline)
       HStack {
        Picker("Note",selection:Binding(get:{selected?.midi ?? 60},set:{ value in update(midi:value) })) {
         ForEach(21...108,id: \.self) { midi in Text(Key(midi:midi).practiceName(in:draft.keySignature)).tag(midi) }
        }.pickerStyle(.menu)
        Spacer()
        Button("Lower",systemImage:"minus") { update(midi:note.midi-1) }.labelStyle(.iconOnly).disabled(note.midi == 21)
        Button("Raise",systemImage:"plus") { update(midi:note.midi+1) }.labelStyle(.iconOnly).disabled(note.midi == 108)
       }.buttonStyle(.bordered)
       Picker("Duration",selection:Binding(get:{selected?.beats ?? 1},set:{ value in update(beats:value) })) {
        ForEach(SongNoteDuration.allCases,id: \.rawValue) { Text($0.title).tag($0.rawValue) }
       }.pickerStyle(.menu)
       HStack {
        Text("Rest before").font(.callout)
        Spacer()
        Picker("Rest before",selection:Binding(get:{selected?.restBefore ?? 0},set:{ value in update(restBefore:value) })) {
         Text("No rest").tag(0.0)
         ForEach(SongNoteDuration.allCases,id: \.rawValue) { Text($0.title).tag($0.rawValue) }
        }.pickerStyle(.menu).labelsHidden()
       }
       Toggle("Tie from previous note",isOn:Binding(get:{selected?.tiedFromPrevious ?? false},set:{ value in update(tiedFromPrevious:value) }))
        .disabled(!draft.canTie(selectedID))
       TextField("Lyric or syllable (optional)",text:Binding(get:{selected?.syllable ?? ""},set:{ value in update(syllable:value) })).textFieldStyle(.roundedBorder)
       if let bar = draft.bar(for:selectedID) {
        let beats = bar.notes.reduce(0) { $0+$1.beats+$1.restBefore }+bar.rest
        Text("Bar \((draft.measures.firstIndex(where:{ $0.id == bar.id }) ?? 0)+1), note \((bar.notes.firstIndex(where:{ $0.id == selectedID }) ?? 0)+1): \(beats.formatted()) \(beats == 1 ? "beat" : "beats") · Meter: \(draft.beatsPerBar)/4\(bar.rest > 0 ? " · Includes \(bar.rest.formatted()) beat of rest" : "")")
         .font(.caption).foregroundStyle(beats > Double(draft.beatsPerBar) ? Color.orange : Color.secondary)
       }
       HStack {
        Button("Insert before") { insert(before:true) }
        Button("Insert after") { insert(before:false) }
       }.buttonStyle(.bordered)
       Button("Delete selected note",systemImage:"trash",role:.destructive) {
        change { value in selectedID = value.delete(note.id) }
       }.buttonStyle(.bordered)
      }.padding().background(.indigo.opacity(0.05),in:RoundedRectangle(cornerRadius:14))
     } else {
      Button("Add first note",systemImage:"plus") { insert(before:false) }.buttonStyle(.borderedProminent)
     }
     Button("Add bar at end",systemImage:"plus.rectangle") {
      let midi = selected?.midi ?? 60
      change { value in selectedID = value.addBar(midi:midi) }
     }.buttonStyle(.bordered)
     if draft.song().playback.count > draft.notes.count {
      Text("Edits to repeated bars apply everywhere they repeat.").font(.caption).foregroundStyle(.secondary)
     }
     Text("Bar lines stay where you edit them; durations are not automatically re-barred. Deleting the last note in a bar removes that bar and its rest. Undo restores it.").font(.caption).foregroundStyle(.secondary)
     Text("Session only: songs and edits reset when the app goes to the background.").font(.caption).foregroundStyle(.secondary)
     if let error = audition.error { Text(error).font(.callout).foregroundStyle(.red) }
    }.padding().padding(.bottom,24)
   }.scrollDismissesKeyboard(.interactively)
    .navigationTitle("Song editor").navigationBarTitleDisplayMode(.inline)
    .toolbar {
     ToolbarItem(placement:.cancellationAction) { Button("Cancel") { stopPreview(); dismiss() } }
     ToolbarItem(placement:.confirmationAction) {
      Button("Apply") { stopPreview(); onApply(draft.song()) }.disabled(draft.notes.isEmpty)
     }
    }
  }.onAppear { visible = true }
   .onDisappear { visible = false; stopPreview() }
   .onChange(of:scenePhase) { _, phase in if phase == .background { visible = false; stopPreview(); dismiss() } }
 }
 private func change(_ edit: (inout SongDraft) -> Void) {
  stopPreview(); undo.append(SongEditSnapshot(draft:draft,selectedID:selectedID))
  if undo.count > 60 { undo.removeFirst(undo.count-60) }
  redo = []; edit(&draft)
 }
 private func update(midi: Int? = nil,beats: Double? = nil,syllable: String? = nil,restBefore: Double? = nil,tiedFromPrevious: Bool? = nil) {
  guard let id = selectedID else { return }
  change { $0.update(id,midi:midi,beats:beats,syllable:syllable,restBefore:restBefore,tiedFromPrevious:tiedFromPrevious) }
 }
 private func insert(before: Bool) {
  let current = selected, id = selectedID
  change { value in selectedID = value.insert(relativeTo:id,before:before,midi:current?.midi ?? 60,beats:current?.beats ?? 1) }
 }
 private func restore(backward: Bool) {
  stopPreview()
  let current = SongEditSnapshot(draft:draft,selectedID:selectedID)
  let previous: SongEditSnapshot?
  if backward { previous = undo.popLast(); if previous != nil { redo.append(current) } }
  else { previous = redo.popLast(); if previous != nil { undo.append(current) } }
  if let previous { draft = previous.draft; selectedID = previous.selectedID }
 }
 private func stopPreview() { operation = UUID(); audition.stop() }
 private func preview() {
  if audition.isPlaying || audition.isPreparing { stopPreview(); return }
  let id = UUID(); operation = id
  let song = draft.song()
  Task {
   guard visible && operation == id else { return }
   await audition.play(song:song,selection:nil,bpm:tempo,repeats:false,articulation:articulation)
  }
 }
}

private struct SongEditStaff: View {
 let draft: SongDraft
 let selectedID: Int?
 let onSelect: (Int) -> Void
 private let slot = 92.0
 private var header: Double { (draft.notes.first?.restBefore ?? 0) > 0 ? 132 : 92 }
 private var geometry: (bottom: Double,height: Double) { ScoreInk.bounds(draft.notes.map(\.midi),keySignature:draft.keySignature) }
 var body: some View {
  if draft.notes.isEmpty {
   ContentUnavailableView("No notes yet",systemImage:"music.note",description:Text("Add a note to begin your song.")).frame(height:220)
  } else {
   ScrollViewReader { reader in
    ScrollView(.horizontal) {
     ZStack(alignment:.topLeading) {
      Canvas { context,size in
       let bottom = geometry.bottom
       ScoreInk.staff(context,width:size.width,bottom:bottom,signature:draft.keySignature != .cMajor,keySignature:draft.keySignature)
       context.draw(Text("\(draft.beatsPerBar)\n4").font(.system(size:19,weight:.semibold)),at:CGPoint(x:76,y:bottom-30))
       let annotations = SongNotation.accidentalChanges(measures:draft.measures,key:draft.keySignature)
       let ends = Set(draft.measures.compactMap { $0.notes.last?.id })
       let rests = Dictionary(uniqueKeysWithValues:draft.measures.filter { $0.rest > 0 }.compactMap { bar in bar.notes.last.map { ($0.id,bar.rest) } })
       for (index,note) in draft.notes.enumerated() {
        let x = header+28+Double(index)*slot
        if note.id == selectedID { context.fill(Path(roundedRect:CGRect(x:x-24,y:8,width:48,height:size.height-16),cornerRadius:8),with:.color(.orange.opacity(0.2))) }
        ScoreInk.note(context,midi:note.midi,x:x,bottom:bottom,beats:note.beats,color:note.id == selectedID ? .indigo : .primary,keySignature:draft.keySignature,annotation:annotations[note.id])
        context.draw(Text(note.syllable).font(.system(size:11)),at:CGPoint(x:x,y:size.height-36))
        context.draw(Text(Key(midi:note.midi).practiceName(in:draft.keySignature)).font(.system(size:11)).foregroundColor(.secondary),at:CGPoint(x:x,y:size.height-17))
        ScoreInk.rest(context,beats:note.restBefore,x:x-43,bottom:bottom)
        if let rest = rests[note.id] { ScoreInk.rest(context,beats:rest,x:x+38,bottom:bottom) }
        if note.tiedFromPrevious && index > 0 { ScoreInk.tie(context,from:x-slot+12,to:x-12,y:ScoreInk.y(note.midi,bottom:bottom,keySignature:draft.keySignature)+17) }
        if ends.contains(note.id) {
         var bar = Path(); bar.move(to:CGPoint(x:x+62,y:bottom-60)); bar.addLine(to:CGPoint(x:x+62,y:bottom))
         context.stroke(bar,with:.color(.secondary),lineWidth:1)
        }
       }
      }.accessibilityHidden(true)
      HStack(spacing:0) {
       Color.clear.frame(width:header)
       ForEach(draft.notes) { note in
        Button { onSelect(note.id) } label: { Color.clear.frame(width:slot,height:geometry.height).contentShape(Rectangle()) }
         .buttonStyle(.plain).id(note.id)
         .accessibilityLabel("\(Key(midi:note.midi).practiceName(in:draft.keySignature)), \(SongNoteDuration(rawValue:note.beats)?.title ?? "note")\(note.id == selectedID ? ", selected" : "")")
       }
       Color.clear.frame(width:90)
      }
     }.frame(width:header+90+Double(draft.notes.count)*slot,height:geometry.height)
    }.onChange(of:selectedID) { _, value in if let value { withAnimation { reader.scrollTo(value,anchor:.center) } } }
   }.frame(height:geometry.height).background(.indigo.opacity(0.035),in:RoundedRectangle(cornerRadius:14))
  }
 }
}
