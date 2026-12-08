# PianoTrainer for iOS

Status: first native SwiftUI prototype on `codex/ios`, targeting iOS 17 or later. Games, Songs, and Calibration tabs are implemented. Songs includes a manually transcribed right-hand melody of We Wish You a Merry Christmas from the supplied sheet photo. Automatic photo recognition is not implemented.

## Build and run

Open `ios/PianoTrainer.xcodeproj` in Xcode, select the PianoTrainer scheme and an iPhone/iPad simulator, then Run. For a physical device, select your development team under Signing & Capabilities and connect your iPhone. Accept microphone permission when starting calibration or practice.

Command-line build:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project ios/PianoTrainer.xcodeproj -scheme PianoTrainer -sdk iphonesimulator -configuration Debug -derivedDataPath /tmp/PianoTrainerDerived CODE_SIGNING_ALLOWED=NO build
```

Pitch checks (run from repository root):

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swiftc -O ios/PianoTrainer/Pitch.swift ios/PianoTrainer/SongPractice.swift ios/Tests/main.swift -o /tmp/piano-pitch-tests
/tmp/piano-pitch-tests
```

The prototype supports range selection, per-key calibration including black keys, skip/back controls, a scrollable key guide, and Find the Note with a treble staff and temporary stars. Release is detected through silence; repeated notes without silence and polyphony are not supported. Data clears when the app backgrounds or the session is cleared. Initial games use natural notes in C4–G5 within the selected range. Room-noise adaptation, calibration review, conventional overlapping keyboard drawing, pattern/challenge games, left-hand accompaniment, and photo recognition remain future milestones. Physical-piano validation is still required.

Both practice and active calibration include a live microphone bar, input level in dB relative to digital full scale (not environmental sound-pressure level), active input name, and a status distinguishing no audio callbacks, quiet input, audible sound without a recognized pitch, and a detected note. Tap Start listening to enable it. The meter works independently of pitch recognition. Short audio callbacks accumulate into an 8,192-sample pitch window; the meter updates immediately without waiting for that window. The permission prompt no longer cancels a pending microphone start when the app temporarily becomes inactive.

## First song

The Songs tab recreates the supplied sheet's right-hand melody in G major and 3/4: 54 written notes across 18 bars including two pickup bars. The opening repeat makes 84 played notes. The score includes note lengths, lyrics, solfege labels, the key signature, and printed rests. It is a manually transcribed built-in score; the photo itself is not copied into the app or repository.

Start song selects the first note and requests the microphone. Three stable matching observations advance immediately to the next note; a release is required before accepting the next answer. Three stable wrong observations show the heard note in red beside the expected note, without advancing. Matching uses calibration when available. Pause/resume preserves position in memory; Restart begins at the first note. Finishing stops the microphone. Leaving Songs pauses playback; entering the background resets song progress. Hidden Games and Calibration screens ignore audio intended for Songs.

This first mode follows only the right-hand melody. Play one note at a time; rhythm, rests, and left-hand accompaniment are not graded. The complete melody is available below the practice panel, with the current written note highlighted; Find note scrolls to its measure. The opening repeat highlights the same written measures on the second pass. Photos taken inside the app and general notation recognition remain future work.

Debug-only launch arguments `--preview-songs --preview-wrong-song-note` open the Songs screen with simulated wrong-note feedback for layout inspection. They do not start audio capture and have no effect in release builds.

## Product

A private piano practice app for a child, with note games, interactive piano calibration, and guided practice from a photograph of sheet music. Use a native SwiftUI interface with audio analysis on the device. Support iPhone and iPad; set the minimum iOS version when creating the Xcode project.

## Privacy contract

- No accounts, Supabase integration, analytics, advertising, or network uploads.
- Process microphone samples on device and discard them after analysis. Never save recordings.
- Keep calibration, scores, progress, sheet images, and recognized songs in memory for the current session only. Clear them when the session ends; do not restore them on launch.
- Do not use a database, preferences, cloud sync, or backups for user content.
- Capture sheet photos inside the app without saving to the photo library. If capture or recognition needs a temporary file, remove it immediately after processing and clean up abandoned temporary files on launch.
- Request microphone and camera access only when needed. Explain why access is requested and provide a recovery path if permission is denied.
- Stop microphone capture when leaving practice/calibration or entering the background. Require an explicit action to resume.

This means calibration must be repeated and sheet music photographed again after closing the session. A persistent local song library or saved calibration would require a deliberate change to this requirement.

## Guided piano calibration

1. Select the number of octaves, with common keyboard presets (for example 49, 61, 76, and 88 keys) and a custom range option.
2. Confirm the lowest and highest keys on an illustrated keyboard. Octave count alone does not determine the starting note: a full piano typically runs A0–C8, while smaller keyboards can start on C or another note.
3. Measure room noise briefly, then show one highlighted key with its note name, octave, and instruction to press and release it.
4. Collect several stable pitch observations for that key. Reject silence, unstable readings, and observations inconsistent with the requested key; show a retry prompt rather than silently accepting them.
5. Advance through the selected range, with a visible progress indicator, repeat/back controls, and a way to skip a key. Include black keys. Offer a shorter reference-key calibration later if full calibration proves too slow.
6. Show a review of accepted, skipped, and uncertain keys. Allow retries before starting practice. Use measured frequencies where reliable and label theoretical-frequency fallbacks for uncalibrated keys.

Keep the selected keyboard range, per-key measured frequency, confidence, and noise threshold in a session model. Display a scrollable keyboard on small screens so the highlighted key remains visible. Calibration compensates for tuning and the listening environment; it does not guarantee reliable detection of chords or every low piano note.

## Practice games

- **Find the note:** show a staff note and recognize the matching piano key. Preserve the existing do/re/mi/fa/sol/la/si labels, with scientific pitch labels available alongside them.
- **Follow the pattern:** present a short sequence and advance one note at a time.
- **Note challenge:** count correct answers during the current round, with encouraging visual feedback. Keep scores in memory only.

Use the calibrated range to select targets. Require stable pitch confidence and a new note onset or release before accepting another answer. A held key must not satisfy repeated targets. Provide a clear listening indicator and explicit start/stop controls.

## Songs from sheet music

Flow: photograph → crop/rotate → recognize notation on device → review and correct → practice.

Musical notation recognition (OMR) is a separate capability from ordinary text OCR. Evaluate an on-device recognizer against real photos before choosing a model or promising broad score support. Review its license, bundle size, runtime, accuracy, and offline behavior. Do not silently substitute a cloud service.

The first recognition milestone should support a clearly photographed, printed, single treble staff with a monophonic melody. Extract pitch, octave, accidental, duration, and rests; account for clef, key signature, barlines, and accidentals within a measure. Mark unsupported or ambiguous notation for correction. Handwritten music, multiple voices, chords, bass staves, ties, repeats, and complex layouts require separate milestones.

Always present the extracted notes for parent review, including uncertain notes and a way to correct them. Provide manual note entry if recognition fails. Do not present an unimplemented scanner as a functioning feature.

Start practice in a forgiving, untimed mode: highlight the current note, listen for a stable matching pitch, and advance only after a new attack. Repeated notes require release/re-attack. Rests do not count as played notes. Offer pause, retry, and restart. Rhythm grading and polyphonic performance tracking come later.

## Proposed implementation boundaries

| Component | Responsibility |
| --- | --- |
| Session state | In-memory keyboard range, calibration, current game, and scanned score |
| Audio input | Permission, microphone lifecycle, sample buffers, interruptions and route changes |
| Pitch detector | Frequency, confidence, input level, silence and onset/release detection |
| Calibration | Guided key selection, stable measurement collection, retries and review |
| Practice engine | Target matching, repeated-note handling, sequencing and session scores |
| Score model | Ordered pitch/rhythm events, source locations and recognition confidence |
| Sheet recognition | Capture preprocessing, offline notation extraction, unsupported-notation reporting |
| SwiftUI screens | Games, Songs, Calibration, staff/keyboard rendering and permission recovery |

Reuse the web app's behavior and solfege conventions as references. Keep iOS code under `ios/`; do not import the web authentication or progress code into the app. The existing browser app remains at the repository root.

## Development milestones

1. Create a buildable Xcode app with Games, Songs, and Calibration navigation, in-memory session state, and microphone/camera usage descriptions. Add build instructions and a simulator build check once the project exists.
2. Implement and verify microphone input and single-note detection, then guided calibration on a real piano. Validate wrong notes, silence, background noise, octave errors, held notes, interruptions, and permission denial.
3. Implement Find the Note with a rendered staff, calibrated note matching, and temporary round scores. Add pattern and challenge games using the same engine.
4. Define the score model and review editor. Validate practice sequencing using manually entered melodies before adding recognition.
5. Prototype on-device OMR against representative sheet photos. Integrate capture, correction, and song practice only after measuring accuracy and documenting supported notation.
6. Validate on a physical iPhone/iPad with the actual piano, including low/high notes, changing microphone distance, repeated notes, and offline use. Confirm no user content survives session reset/relaunch and no outbound connections occur.

## Current development environment

The repository was reviewed at main commit `d28bb1f`. It is a dependency-free browser app, with Supabase loaded from a CDN and a GitHub Pages deployment restricted to `main` pushes. Its detector uses autocorrelation and frame-based acceptance; it has no calibration, sheet recognition, or native app target.

Xcode 27.2 is installed. Commands use an explicit `DEVELOPER_DIR` because the system default still points to standalone command-line tools. Physical-device testing needs signing configured in Xcode.
