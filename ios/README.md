# PianoTrainer for iOS

Status: development brief on `codex/ios`. No iOS app target has been implemented yet.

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

Swift command-line tools are installed on this machine, but `xcodebuild` currently reports that full Xcode is not selected/available. Install/select full Xcode before creating and validating the iOS app target. Physical-device testing also needs signing configured in Xcode.
