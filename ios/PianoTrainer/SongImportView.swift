import SwiftUI
import UIKit

enum SongImportRoute: String, Identifiable {
 case photoHelp, paste
 var id: String { rawValue }
}
struct PhotoSongHelpView: View {
 @Environment(\.dismiss) private var dismiss
 @State private var copied = false
 var body: some View {
  NavigationStack {
   ScrollView {
    VStack(alignment:.leading,spacing:18) {
     Text("Photo → ChatGPT → song").font(.title2.bold())
     Text("1. Take a clear, upright photo of the whole score. For multiple pages, include them in reading order.")
     Text("2. Attach the photo in ChatGPT and paste the transcription prompt below. The prompt asks for the complete JSON in one code block. Tap Copy on that code block.")
     Text("3. Return to Songs → Import song. Choose Paste JSON and tap Paste, then Review. The transcription opens directly in the editor; compare it with your sheet before Apply.")
     Button(copied ? "Prompt copied" : "Copy ChatGPT prompt",systemImage:"doc.on.doc") {
      UIPasteboard.general.string = SongFile.transcriptionPrompt; copied = true
     }.buttonStyle(PianoPrimaryButton())
     Text("This route uses ChatGPT outside the app. PianoTrainer does not upload photos or contact an AI service. Automatic in-app camera recognition is not implemented.").font(.callout).foregroundStyle(.secondary)
     Text("For a two-handed piano song, include both complete staves. The prompt identifies the upper treble/right-hand and lower bass/left-hand parts and aligns them by beat. Simultaneous notes share a step; ties let one hand hold a key while the other plays new notes. Unclear readings should be marked for review.").font(.callout).foregroundStyle(.secondary)
     DisclosureGroup("Show transcription prompt") {
      Text(SongFile.transcriptionPrompt).font(.system(.caption,design:.monospaced)).textSelection(.enabled).padding(.top)
     }
    }.padding()
   }.pianoScreen().navigationTitle("Photo to song").navigationBarTitleDisplayMode(.inline)
    .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { dismiss() } } }
  }.pianoScreen()
 }
}
struct PasteSongView: View {
 @Environment(\.dismiss) private var dismiss
 @State private var text = ""
 @State private var error: String?
 let onImport: (ImportedSong) -> Void
 var body: some View {
  NavigationStack {
   ScrollView {
    VStack(alignment:.leading,spacing:16) {
     Text("Paste the JSON returned by ChatGPT. It will open as a draft for review; importing does not immediately replace or play a song.").font(.callout)
     PasteButton(payloadType:String.self) { values in if let first = values.first { text = first; error = nil } }
     TextEditor(text:$text).font(.system(.caption,design:.monospaced)).autocorrectionDisabled().textInputAutocapitalization(.never)
      .frame(minHeight:320).padding(6).overlay(RoundedRectangle(cornerRadius:8).stroke(.secondary.opacity(0.4)))
      .accessibilityLabel("Song JSON")
     if let error { Text(error).font(.callout).foregroundStyle(.red).textSelection(.enabled) }
     Text("Only the song data is read. Review notes and uncertain guesses appear in the editor.").font(.caption).foregroundStyle(.secondary)
    }.padding()
   }.pianoScreen().navigationTitle("Import JSON").navigationBarTitleDisplayMode(.inline)
    .toolbar {
     ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
     ToolbarItem(placement:.confirmationAction) {
      Button("Review") {
       do { onImport(try SongFile.decode(Data(text.utf8))) }
       catch { self.error = error.localizedDescription }
      }.disabled(text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
     }
    }
  }.pianoScreen()
 }
}
