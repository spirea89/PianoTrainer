import SwiftUI
import UIKit

// Appearance is a local preference, independent of song content and progress.
enum PianoTheme: String, CaseIterable, Identifiable {
 case kids, classic
 var id: String { rawValue }
 var name: String { self == .kids ? "Kids" : "Classic" }
 var tagline: String { self == .kids ? "A little play. A lot of music." : "A quieter space to learn." }
 var details: String { self == .kids ? "Bright accents, rounded lettering, and playful details." : "Warm paper, forest green, and elegant serif headings." }
 private func color(_ light: UInt32,_ dark: UInt32) -> Color {
  Color(UIColor { traits in
   let value = traits.userInterfaceStyle == .dark ? dark : light
   return UIColor(red:Double((value>>16)&255)/255,green:Double((value>>8)&255)/255,blue:Double(value&255)/255,alpha:1)
  })
 }
 var canvas: Color { self == .kids ? color(0xEEF7F5,0x151B28) : color(0xF5F1E9,0x171C1A) }
 var surface: Color { self == .kids ? color(0xFFFFFF,0x222A3C) : color(0xFFFCF6,0x252C28) }
 var accent: Color { self == .kids ? color(0x6543B4,0xC6B3FF) : color(0x24584B,0xB7D7C6) }
 var accentInk: Color { color(0xFFFFFF,0x181D22) }
 var wash: Color { self == .kids ? color(0xEAE2FF,0x342D49) : color(0xE5EDE5,0x303D34) }
 var highlight: Color { self == .kids ? color(0xFFD58C,0xE3B66B) : color(0xB38542,0xD4BA87) }
 var secondaryText: Color { self == .kids ? color(0x596475,0xBAC3D4) : color(0x5C665F,0xB6C0B9) }
 var border: Color { self == .kids ? color(0xDCE7E6,0x3C465A) : color(0xDED8CC,0x444F46) }
 var paper: Color { self == .kids ? color(0xFFFEFC,0x232A38) : color(0xFFFCF4,0x252C28) }
 var radius: Double { self == .kids ? 24 : 15 }
 var bodyDesign: Font.Design { self == .kids ? .rounded : .default }
 func heading(_ size: CGFloat = 30) -> Font {
  .system(size:size,weight:self == .kids ? .bold : .regular,design:self == .kids ? .rounded : .serif)
 }
 var sectionTitle: Font { .system(.title2,design:self == .kids ? .rounded : .serif).weight(self == .kids ? .bold : .regular) }
 var title: Font { .system(.largeTitle,design:self == .kids ? .rounded : .serif).weight(self == .kids ? .bold : .regular) }
}
private struct PianoThemeKey: EnvironmentKey { static let defaultValue = PianoTheme.kids }
extension EnvironmentValues {
 var pianoTheme: PianoTheme {
  get { self[PianoThemeKey.self] }
  set { self[PianoThemeKey.self] = newValue }
 }
}
private struct PianoScreen: ViewModifier {
 @Environment(\.pianoTheme) private var theme
 func body(content: Content) -> some View {
  content
   .font(.system(.body,design:theme.bodyDesign))
   .background(theme.canvas.ignoresSafeArea())
   .toolbarBackground(theme.canvas,for:.navigationBar)
   .toolbarBackground(.visible,for:.navigationBar)
 }
}
private struct PianoCard: ViewModifier {
 @Environment(\.pianoTheme) private var theme
 var padding: CGFloat
 func body(content: Content) -> some View {
  content.padding(padding)
   .background(theme.surface,in:RoundedRectangle(cornerRadius:theme.radius))
   .overlay(RoundedRectangle(cornerRadius:theme.radius).stroke(theme.border,lineWidth:1))
   .shadow(color:.black.opacity(theme == .kids ? 0.035 : 0.015),radius:12,y:5)
 }
}
extension View {
 func pianoScreen() -> some View { modifier(PianoScreen()) }
 func pianoCard(padding: CGFloat = 18) -> some View { modifier(PianoCard(padding:padding)) }
}
struct PianoPrimaryButton: ButtonStyle {
 @Environment(\.pianoTheme) private var theme
 @Environment(\.isEnabled) private var enabled
 func makeBody(configuration: Configuration) -> some View {
  configuration.label.font(.system(.headline,design:theme.bodyDesign))
   .padding(.horizontal,20).padding(.vertical,13)
   .foregroundStyle(theme.accentInk)
   .background(theme.accent.opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.35),in:RoundedRectangle(cornerRadius:theme == .kids ? 18 : 10))
 }
}

// A decorative keyboard drawn in the app rather than a downloaded image.
struct PianoMotif: View {
 let theme: PianoTheme
 var body: some View {
  ZStack {
   RoundedRectangle(cornerRadius:theme == .kids ? 24 : 14).fill(theme.wash)
   if theme == .kids {
    Image(systemName:"sparkle").font(.system(size:15,weight:.bold)).foregroundStyle(theme.accent).offset(x:29,y:-29)
    Circle().fill(theme.highlight).frame(width:12,height:12).offset(x:-29,y:27)
   }
   Canvas { context,size in
    let width = size.width/7, top = size.height*0.22, height = size.height*0.57
    for key in 0..<7 {
     let rect = CGRect(x:Double(key)*width+1,y:top,width:width-2,height:height)
     context.fill(Path(roundedRect:rect,cornerRadius:3),with:.color(.white))
     context.stroke(Path(roundedRect:rect,cornerRadius:3),with:.color(.black.opacity(0.12)),lineWidth:0.6)
    }
    for key in [1,2,4,5,6] {
     let rect = CGRect(x:Double(key)*width-width*0.3,y:top,width:width*0.6,height:height*0.62)
     context.fill(Path(roundedRect:rect,cornerRadius:2),with:.color(Color(red:0.15,green:0.18,blue:0.2)))
    }
   }.padding(14).rotationEffect(.degrees(theme == .kids ? -8 : 0))
  }.accessibilityHidden(true)
 }
}
struct PianoPageHeading: View {
 @Environment(\.pianoTheme) private var theme
 let eyebrow: String
 let title: String
 let subtitle: String
 var compact = false
 var body: some View {
  HStack(spacing:16) {
   VStack(alignment:.leading,spacing:9) {
    Text(eyebrow.uppercased()).font(.system(.caption2,design:theme.bodyDesign).weight(.bold)).tracking(1.7).foregroundStyle(theme.accent)
    Text(title).font(compact ? theme.sectionTitle : theme.title).fixedSize(horizontal:false,vertical:true)
    Text(subtitle).font(.system(.subheadline,design:theme.bodyDesign)).foregroundStyle(theme.secondaryText).fixedSize(horizontal:false,vertical:true)
   }.frame(maxWidth:.infinity,alignment:.leading)
   PianoMotif(theme:theme).frame(width:compact ? 64 : 82,height:compact ? 78 : 104)
  }.pianoCard()
 }
}
struct PianoStatus: View {
 @Environment(\.pianoTheme) private var theme
 let text: String
 var symbol = "music.note"
 var body: some View {
  Label(text,systemImage:symbol).font(.system(.callout,design:theme.bodyDesign).weight(.medium))
   .foregroundStyle(theme.accent).frame(maxWidth:.infinity,alignment:.leading)
   .padding(14).background(theme.wash,in:RoundedRectangle(cornerRadius:theme == .kids ? 16 : 10))
 }
}

struct AppearanceView: View {
 @State private var showPrivacy = false
 @Environment(\.pianoTheme) private var theme
 @Binding var selection: PianoTheme
 var body: some View {
  NavigationStack {
   ScrollView {
    VStack(alignment:.leading,spacing:22) {
     VStack(alignment:.leading,spacing:10) {
      Text("A look for every pianist").font(theme.title)
      Text("Choose the mood for your music time. Your choice is saved on this iPhone.").font(.subheadline).foregroundStyle(theme.secondaryText)
     }
     ForEach(PianoTheme.allCases) { option in
      Button { selection = option } label: {
       HStack(spacing:18) {
        PianoMotif(theme:option).frame(width:82,height:110)
        VStack(alignment:.leading,spacing:8) {
         HStack {
          Text(option.name).font(option.heading(29))
          Spacer()
          Image(systemName:selection == option ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(option.accent)
         }
         Text(option.tagline).font(.system(.subheadline,design:option.bodyDesign).weight(.semibold))
         Text(option.details).font(.system(.caption,design:option.bodyDesign)).foregroundStyle(option.secondaryText)
        }
       }.padding(20).foregroundStyle(.primary)
        .background(option.surface,in:RoundedRectangle(cornerRadius:option.radius))
        .overlay(RoundedRectangle(cornerRadius:option.radius).stroke(selection == option ? option.accent : option.border,lineWidth:selection == option ? 2 : 1))
      }.buttonStyle(.plain)
       .accessibilityLabel("\(option.name) theme")
       .accessibilityValue(selection == option ? "Selected" : "Not selected")
       .accessibilityHint("Apply this appearance throughout the app")
     }
     Button("Privacy",systemImage:"hand.raised") { showPrivacy = true }.buttonStyle(.bordered)
     Label("Themes change the look. Your songs, notes, and practice modes work the same way.",systemImage:"pianokeys")
      .font(.callout).foregroundStyle(theme.secondaryText).padding(.horizontal,4)
    }.padding(20).padding(.bottom,24)
   }.pianoScreen().navigationTitle("Style").navigationBarTitleDisplayMode(.inline)
    .sheet(isPresented:$showPrivacy) { PianoPrivacyView() }
  }.pianoScreen()
 }
}

struct PianoInfoBox<Content: View>: View {
 @State private var expanded = false
 let title: String
 @ViewBuilder var content: () -> Content
 var body: some View {
  DisclosureGroup(isExpanded:$expanded) {
   VStack(alignment:.leading,spacing:14) { content() }
    .font(.callout).foregroundStyle(.secondary).padding(.top,12)
    .frame(maxWidth:.infinity,alignment:.leading)
  } label: { Label(title,systemImage:"info.circle").font(.headline) }
   .pianoCard()
 }
}

struct PianoPrivacyView: View {
 @Environment(\.dismiss) private var dismiss
 var body: some View {
  NavigationStack {
   ScrollView {
    VStack(alignment:.leading,spacing:18) {
     Text("Your piano practice stays on your device.").font(.title2.bold())
     Text("PianoTrainer does not collect or transmit personal data. There are no accounts, advertisements, analytics, or tracking SDKs.")
     Text("The microphone is used only while you choose to calibrate or practise. Audio is analysed on this device to recognise notes. It is never recorded to a file or uploaded.")
     Text("Your songs, keyboard range, calibration, and theme are stored locally. Songs and calibration are excluded from device backup. Practice results are temporary. You can reset calibration in Calibration, remove songs in Songs, or delete the app to remove its local data.")
     Text("Photo transcription is optional and happens outside PianoTrainer. If you send a sheet photo to ChatGPT, that service handles it under its own privacy terms. PianoTrainer does not upload photos or contact ChatGPT.")
     Text("Files that you choose from iCloud Drive or another provider remain subject to that provider’s settings. Copies stored by PianoTrainer stay locally in the app.")
     Text("Updated 14 December 2026").font(.caption).foregroundStyle(.secondary)
    }.padding()
   }.pianoScreen().navigationTitle("Privacy").navigationBarTitleDisplayMode(.inline)
    .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { dismiss() } } }
  }.pianoScreen()
 }
}

// Each visible activity owns a request, so one screen cannot release another's.
@MainActor enum PianoScreenAwake {
 private static var owners: Set<UUID> = []
 static func set(_ enabled: Bool,owner: UUID) {
  if enabled { owners.insert(owner) } else { owners.remove(owner) }
  UIApplication.shared.isIdleTimerDisabled = !owners.isEmpty
 }
 #if DEBUG
 static func verify() {
  let first = UUID(), second = UUID()
  set(true,owner:first)
  precondition(UIApplication.shared.isIdleTimerDisabled,"Practice must prevent automatic screen lock")
  set(true,owner:second); set(false,owner:first)
  precondition(UIApplication.shared.isIdleTimerDisabled,"Another active screen must retain its request")
  set(false,owner:second)
  precondition(!UIApplication.shared.isIdleTimerDisabled,"Stopping all activities must restore automatic screen lock")
  print("SCREEN AWAKE CHECK passed: active, overlapping activities, and restored Auto-Lock")
 }
 #endif
}
private struct PianoScreenAwakeModifier: ViewModifier {
 @Environment(\.scenePhase) private var phase
 @State private var owner = UUID()
 let enabled: Bool
 private var requested: Bool { enabled && phase == .active }
 func body(content: Content) -> some View {
  content
   .onAppear { PianoScreenAwake.set(requested,owner:owner) }
   .onChange(of:requested) { _, value in PianoScreenAwake.set(value,owner:owner) }
   .onDisappear { PianoScreenAwake.set(false,owner:owner) }
 }
}
extension View {
 func pianoKeepsScreenAwake(_ enabled: Bool) -> some View {
  modifier(PianoScreenAwakeModifier(enabled:enabled))
 }
}
