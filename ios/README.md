# PianoTrainer for iOS

Status: first native SwiftUI prototype on `codex/ios`, targeting iOS 17 or later. Games, Songs, and Calibration tabs are implemented, including locally saved song creation and staff editing with left/right hands. Songs includes the right-hand melody and left-hand bass accompaniment of We Wish You a Merry Christmas from the supplied grand-staff photo. Automatic photo recognition is not implemented.

## Build and run

Open `ios/PianoTrainer.xcodeproj` in Xcode, select the PianoTrainer scheme and an iPhone/iPad simulator, then Run. For a physical device, select your development team under Signing & Capabilities and connect your iPhone. Accept microphone permission when starting calibration or practice.

Command-line build:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project ios/PianoTrainer.xcodeproj -scheme PianoTrainer -sdk iphonesimulator -configuration Debug -derivedDataPath /tmp/PianoTrainerDerived CODE_SIGNING_ALLOWED=NO build
```

Pitch checks (run from repository root):

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swiftc -O ios/PianoTrainer/Pitch.swift ios/PianoTrainer/SongPractice.swift ios/PianoTrainer/SongImport.swift ios/Tests/main.swift -o /tmp/piano-pitch-tests
/tmp/piano-pitch-tests
```

The prototype supports range selection, per-key calibration including black keys, skip/back controls, a scrollable key guide, and Find the Note with a treble staff and temporary stars. Repeated notes use silence or a fresh amplitude attack; a different correct pitch can follow without silence. Games/calibration retain the single-pitch detector. Songs adds best-effort polyphonic recognition, with individual-key practice still available. Calibration and the selected keyboard range are saved locally in a separate calibration.json archive, excluded from device backup, and restored at launch. Games and Songs automatically use saved per-key frequencies; uncalibrated keys use standard tuning. Backgrounding stops audio and clears temporary stars but preserves calibration and saved songs. Reset saved calibration removes measured tuning; changing the range preserves measurements. Initial games use natural notes in C4–G5 within the selected range. Room-noise adaptation, calibration review, conventional overlapping keyboard drawing, pattern/challenge games, and automatic photo recognition remain future milestones. Physical-piano validation is still required.

Both practice and active calibration include a live microphone bar, input level in dB relative to digital full scale (not environmental sound-pressure level), active input name, and a status distinguishing no audio callbacks, quiet input, audible sound without a recognized pitch, and a detected note. Tap Start listening to enable it. The meter works independently of pitch recognition. Short audio callbacks accumulate into a 4,096-sample pitch window; the meter updates immediately without waiting for that window. The permission prompt no longer cancels a pending microphone start when the app temporarily becomes inactive.

## First song

The Songs tab recreates both staves of the supplied sheet in G major and 3/4: 54 written right-hand notes and 21 bass attacks across 18 bars including two pickup bars. The opening repeat makes 84 melody onsets and 31 bass attacks over 72 quarter-note beats. Simultaneous notes share the same horizontal position. Held bass notes are played continuously and displayed as half/dotted-half notes rather than repeated fragments. The two-beat endings complement their pickups; repeat dots are not rests. The photo itself is not copied into the app or repository.

After demonstrating the active range, Practice selects its first note and requests the microphone. Two stable matching observations advance immediately to the next note. Repeated pitches need a release or fresh attack; different matching pitches can follow without silence. In Listen & play, a stable wrong attempt is recorded red beside the expected note and advances; Practice only continues waiting for the correct note. Matching uses calibration when available. Pause/resume preserves position in memory; Restart begins at the active range’s first note. Finishing stops the microphone. Leaving Songs pauses playback; entering the background resets song progress. Hidden Games and Calibration screens ignore audio intended for Songs.

The score scrolls continuously with the right-hand treble staff above the left-hand bass staff. Hand labels and purple/blue notes identify each part. Hand-specific rests remain visible, including the silent left-hand pickup. A shared current-step highlight and cut lines align both staves. A wrong note appears in red beside the expected part. Listen & play records stable attempts together or individually, including wrong pitches, to complete a full pass. Practice only waits for correct keys. Exact onset timing and rhythm are not graded. The repeat is unfolded into playback order. Photos taken inside the app and general notation recognition remain future work.

Debug-only launch arguments `--preview-songs --preview-wrong-song-note` (optionally `--preview-song-progress` to inspect automatic scrolling) open the Songs screen with simulated wrong-note feedback for layout inspection. They do not start audio capture and have no effect in release builds.

## Listen and repeat passages

Tap **Mark passage**, then tap the first note to place only a Start cut line. No passage is selected or shaded yet. Scroll if needed and tap the last note to place the End cut line; the chosen span is then shaded blue. Both endpoints are inclusive, so tapping the same note twice makes a single-note exercise. An end before the start is rejected with a prompt. Drag either blue line horizontally to adjust it; lines snap between notes and cannot cross, preserving at least one note. VoiceOver adjustment actions move each cut one note at a time. Swipe outside the handles to scroll the staff. The rest of the full song stays visible and dimmed. **Cancel marking** restores the previous passage; **Use full song** removes the selection.

**Listen** plays the full song or marked passage using an in-memory synthesized piano-like melody. A tempo slider controls 40–140 BPM. The **Legato / Non-legato** control chooses articulation (Legato by default): legato sustains through each note and adds a short overlapping release into the next note; non-legato leaves a 10% gap. Both preserve printed rests, tempo, and passage duration, and stop at the selection boundary. Playback follows printed durations and rests, and its cursor scrolls the same staff. **Stop sound** stops playback. **Practice** starts an alternating lesson: the app demonstrates the active passage once, automatically starts microphone matching at its first note, records one attempt per required note, then demonstrates the same passage again, preserving the completed round’s review colors. This repeats until Pause. The round counter increments only after the student completes the entire range. A banner above the staff identifies App’s turn, Your turn, and paused states. **Loop Listen** repeats only standalone Listen previews. Pause/resume and restart retain the selected range; resuming a paused student turn preserves its position, while resuming an interrupted demonstration replays the example. Changing the passage stops the current activity and resets the lesson. Loop Listen is disabled during an alternating lesson. Changing tempo or articulation during a demonstration pauses it; the new setting applies on Resume. During the student turn those settings apply to the next demonstration without interrupting microphone practice.

Playback and microphone practice are mutually exclusive. Only natural demonstration completion starts the student turn, after a 300 ms settling interval. Stop, pause, errors, interruptions, edits, and stale completion callbacks cannot automatically restart capture. Permission denial pauses the lesson and preserves a retry path. Playback stops on interruptions, backgrounding, and leaving Songs. Passage/progress state clears on backgrounding. No audio files, recordings, selections, or progress are persisted. Listening supports both hands and simultaneous grouped notes; the built-in Christmas example includes the bass accompaniment.

Tests cover passage boundaries, single-note ranges, loop wraparound and held-note protection, full-song restoration, tempo/duration/rest scheduling, synthesized pitch, silent rests, and waveform endpoints, cut-line constraints, and legato overlap/rest handling. Debug-only `--preview-song-passage` selects an example passage; `--preview-song-start-cut` shows the pending single Start line after one tap. `--verify-song-playback` runs muted simulator checks for playback looping, stopping, automatic completion, and microphone exclusion.

## Playback keyboard guide

A conventional piano keyboard appears directly below the song staff, with white keys, overlapping black keys, solfege labels, and octave numbers. Its range covers the entire song with context keys on each side, remaining stable when a passage is selected. During **Listen**, the sounding keys light up in indigo with an orange outline. The audio player's sample clock drives these highlights at the selected tempo; printed rests and non-legato gaps release the keys, and legato overlap can briefly hold two keys. A fresh press animation distinguishes repeated notes and repeated single-note loops. Stop, natural completion, interruptions, and leaving Songs release all highlights. During the student turn, the keyboard instead shows recognized microphone pitches: green for a correct key and red for a wrong key. The just-accepted held note keeps its color when the staff advances. Silence releases it, and a fresh strike or new pitch updates its classification. The keyboard range expands to include heard notes outside the melody so wrong octaves remain visible; this extra range clears before the next demonstration. Keys do not play sound when tapped.

Checks cover black/white-key placement (including fa-sharp between fa and sol), complete score coverage, rest/gap releases, legato overlap, selection/repeat timing, and clearing keys after playback. Debug-only `--preview-song-keyboard` highlights fa-sharp for layout inspection. The muted playback lifecycle check also reports pressed keys, repeated strike updates, and released keys after Stop and completion.

## Create and edit songs

In Songs, tap **Edit song** for the current melody or **New song** to start a new one. The editor shows the written score: tap any note, choose its pitch in solfege/octave notation (or use the semitone −/+ controls), change its duration, and optionally edit its lyric/syllable. **Insert before**, **Insert after**, and **Delete selected note** modify the selected bar; **Add bar at end** appends a new bar. Supported durations are sixteenth, eighth, dotted eighth, quarter, dotted quarter, half, dotted half, and whole notes. The staff draws the corresponding heads, stems, flags, dots, and accidental cancellations. C-major, F-major, and G-major signatures and 2/4, 3/4, or 4/4 headers are available.

**Undo/Redo** retain up to 60 draft changes. **Preview** auditions the draft using the current listening tempo/articulation. Any edit stops that preview. **Apply** saves and updates the current song or adds a new one to the local song picker; **Cancel** discards the draft. The last note can be deleted while drafting, but Apply/Preview are disabled until another note is added. Repeated bars retain stable written-note IDs: edits, insertions, and deletions affect every occurrence, while playback order and inherited rests stay intact. Removing a bar's last note removes that bar and its rest; Undo can restore it.

Bar boundaries are preserved while editing; note lengths are not automatically re-barred or tied across bars. The inspector shows each bar's total beats and highlights overflow so the parent can adjust it. Key-signature changes preserve absolute pitches, adding accidentals where needed rather than transposing the melody. New songs start with do 4 in C major and 3/4.

Applying edits clears old passage cuts and cancels playback, microphone capture, and pending lesson handoffs before practice is rebuilt from the edited notes. Applied songs and edits are saved atomically to the local app library and restored on launch. Draft changes are discarded on Cancel or backgrounding. No accounts or network storage are used. A save error keeps the draft open and leaves the in-memory library unchanged.

Checks cover draft/source isolation, repeat-preserving edits and insertions, deletion and rebuilding empty drafts, unique IDs, new-song metadata, edited playback durations and practice pitches, and accidental cancellation. Debug-only `--preview-song-editor` and `--preview-new-song` open the editor for layout checks; `--verify-song-editing` checks applying edits and creating/selecting a session song.

## Alternating lesson checks

The command-line suite checks demonstration/input/paused transitions, cancellation of late callbacks, completion of an entire selected passage before replay, calibration-aware recognized keys, correct held-key color across cursor advances, wrong-key and wrong-octave feedback, and keyboard range expansion. Debug-only `--verify-song-lesson` runs muted real playback, then substitutes microphone readiness and synthetic student notes to check automatic handoff, recording wrong attempts, replay after completion, and stopping while paused. This integration check does not access the host microphone. `--preview-practice-keyboard` shows recognized wrong-note feedback for layout inspection. Physical-piano validation is still required for the microphone path and acoustic settling interval.

## Recognition responsiveness

All modes share a lower RMS threshold (0.002 instead of 0.008), 1,024-frame microphone callbacks, and a rolling 4,096-frame window instead of 8,192 frames. At 48 kHz, the window spans about 85 ms; total response time also includes analysis and confirmation. Audio chunks accumulate in order; old queued analysis is skipped while keeping the samples, so slow work cannot leave gaps in the pitch window. The detector searches normalized squared differences on an averaged signal, then refines the pitch at the original sample rate. This avoids the full expensive lag search at full resolution, including in Debug builds.

Games and Songs require two matching observations instead of three, with a 48-cent tolerance that stays below half a semitone. Calibration uses three measurements instead of four and allows 35 cents of variation instead of 20. A fresh amplitude attack can re-arm repeated song notes over an acoustic decay; a steady held note cannot advance repeated targets. Attack recognition is a heuristic and needs testing on the actual piano. Quiet/harmonic synthetic notes, soft sol, adjacent/wrong notes, noise, repeated notes, and the full song are covered by command-line checks. Actual latency and accuracy still require physical-device validation.

## Product

A private piano practice app for a child, with note games, interactive piano calibration, and guided practice from a photograph of sheet music. Use a native SwiftUI interface with audio analysis on the device. Support iPhone and iPad; set the minimum iOS version when creating the Xcode project.

## Privacy contract

- No accounts, Supabase integration, analytics, advertising, or network uploads.
- Process microphone samples on device and discard them after analysis. Never save recordings.
- Keep calibration, game scores, practice progress, and microphone analysis in memory for the current session only. Save only applied song content locally, as explicitly requested.
- Song content uses an atomic JSON archive in Application Support/PianoTrainer/songs.json, excluded from device backups. Do not use accounts, cloud sync, or analytics. Deleting the app removes its local song library.
- Capture sheet photos inside the app without saving to the photo library. If capture or recognition needs a temporary file, remove it immediately after processing and clean up abandoned temporary files on launch.
- Request microphone and camera access only when needed. Explain why access is requested and provide a recovery path if permission is denied.
- Stop microphone capture when leaving practice/calibration or entering the background. Require an explicit action to resume.

Calibration must be repeated after the session ends. Applied songs persist between launches; this is the deliberate local-storage exception requested for song creation. Raw photos and microphone recordings are not stored.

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

Start practice in a forgiving, untimed mode: highlight the current note, listen for a stable matching pitch, and advance only after a new attack. Repeated notes require release/re-attack. Rests do not count as played notes. Offer pause, retry, and restart. Strict rhythm and polyphonic performance grading come later.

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


## Import from sheet photos

Songs → Import song → Photo with ChatGPT provides a copyable transcription prompt. Attach a photo in ChatGPT; the prompt requests the complete JSON in a single copyable code block instead of a download. Tap Copy in ChatGPT, then use Paste JSON → Paste → Review. From Files remains available for existing files. Successful imports open a new draft directly in the editor; Apply saves it to the local library. Review comments are expanded for checking uncertain notes against the photo. The existing song is preserved when importing or cancelling.

This is photo-assisted transcription through ChatGPT, not automatic camera recognition inside the app. No photos are uploaded by PianoTrainer. Imported songs are saved locally when you tap Apply. Keep the original JSON externally if you also want a separate copy.

See [SONG_IMPORT.md](SONG_IMPORT.md) for the format and limitations. Examples in `Examples/` include a full built-in regression file and explicitly labeled opening excerpts from the supplied O, brad frumos! and Silent Night photos. These excerpts are not complete transcriptions.

The editor supports rests before notes and ties from the previous note. Ties sustain one sound during playback and require one strike in untimed practice. They must join matching pitches without an intervening rest; edits that invalidate a tie remove it.


## Two-hand songs and local library

The score keeps the continuous horizontal passage selection. Right-hand notes are purple on the treble staff; left-hand notes are blue on a bass staff. A legend and L/R text labels supplement color, including accessibility labels. Both staves align at each time step. Choose Both hands, Left only, or Right only for playback and practice. The hand filter does not modify the saved score.

In the editor, assign the main note's hand and use Add simultaneous note to build a group (up to eight distinct pitches). Each added pitch has its own hand and tie control. A step has one duration. For independent rhythms, subdivide at note starts/releases and tie a held pitch across steps while the other hand changes notes. Preview and Listen mix simultaneous pitches; ties sustain independently in both articulation modes. Selected passages reattack held notes at their start and stop at their end.

Songs uses a separate polyphonic detector to gather the required keys together or individually. Each confirmed pitch is retained while waiting for the others, so uneven volumes and rolled chords are allowed. A shared key must release or receive a fresh attack before a repeated occurrence can advance. Tied continuations need no new strike except at the beginning of a selected passage. This is forgiving practice, not strict chord-performance grading; ambiguous octaves and room/piano acoustics still require physical-device testing.

Apply saves the complete library, including changes to existing songs, before closing the editor. Backgrounding stops sound and clears progress but retains the library. From Songs, the trash button deletes the selected song after confirmation when at least one other song remains. Files are local to the app and excluded from backup; no audio, calibration, or progress is saved. Loading invalid files preserves them and blocks saving until loading succeeds, avoiding accidental replacement. Save errors keep the draft open for retry.

Tests cover simultaneous playback, independent partial ties, selected tie boundaries, mixed audio levels, hand-filtered timing, chord completion in either order, wrong-key rejection, held-key protection, legacy imports, and fresh-instance disk roundtrips with chords/repeats. Invalid saves and corrupt loads preserve existing files. Debug preview: `--preview-songs --preview-two-hand-song`, optionally `--preview-song-editor`.


Simulator persistence verification: launch with `--preview-songs --verify-song-storage --verify-song-editing` to save edits and a created melody, then terminate and relaunch with `--preview-songs --verify-song-storage`. The log reports both restored songs. This simulator-only path uses `songs-verification.json`, separate from the real library; other preview launches bypass disk writes. Both the editor save path and a fresh process loading the library have been verified.


## Grand-staff transcription correction

The original Christmas photograph contains a treble/bass grand staff. The built-in score now includes the bass part, including the bridge C-sharp, rests, repeat, and pickup-length endings. When loading an older local library, only an exactly unchanged copy of the previous built-in melody is upgraded; edited or renamed copies are preserved. The full corrected file is `Examples/christmas.pianotrainer.json`.

The import prompt now explicitly identifies the staff layout, matches upper/lower measures by beat, requires both hands, and distinguishes repeat dots from rests. Optional `staffLayout` (`grand` or `treble`) preserves both staves even when one hand is silent for a whole song/excerpt. Older files infer layout from their hand labels. The editor provides a Score layout menu; left-hand notes always keep the lower staff visible. Each staff reconstructs its written durations independently from the shared playback steps, without changing audio or practice timing.


## Left-hand clef

Hand assignment and clef are independent. In Edit song → Left-hand clef, choose Treble clef to use the same positions as the upper staff, or Bass clef for a conventional piano bass part. Mi4/E4 is the treble bottom line and is above a bass staff; changing clef never transposes the pitch. The choice affects the clef symbol, note positions, ledger lines, stems, ties, key signature, and wrong-note display in both editor and practice. Apply saves it with the song. New manually created beginner songs default to two treble clefs when a left part is added; existing songs and older imports retain bass by default. The Christmas photo remains treble/bass. Debug layout reproduction: `--preview-songs --preview-left-treble --preview-song-editor`.


## Simultaneous-note recognition

Songs uses an 8,192-sample observation window with a Hann-windowed FFT alongside the existing single-note path. Half-rate averaging reduces FFT work on common 44.1/48 kHz inputs while preserving the window duration. Peaks map to calibrated piano keys with the existing sub-semitone tolerance. Relative level/noise gates allow a softer hand, while harmonic-family checks reduce false octave/chord matches from a single note. When spectral pitches are available, redundant monophonic analysis is skipped to avoid slowing chord frames. Games/calibration do not run this extra analysis. Samples and spectra remain in memory; no recordings or network processing are used.

Each required key needs two stable observations, independently of other keys. Partially completed steps retain accepted notes; slightly rolled input is allowed with no strict onset deadline in untimed practice. Holding a chord cannot clear its next repeated occurrence without release, per-key disappearance, or a fresh attack. In Practice only, a wrong adjacent key does not count as correct. In Listen & play it is recorded as an incorrect attempt. Additional pitches can be shown red but do not count toward requested keys; this forgiving mode is not strict extra-note grading. When spectral evidence is absent the existing single-pitch path remains a fallback. The keyboard lights multiple keys with individual green/red feedback.

Synthetic checks cover two/three-note mixtures at 44.1/48 kHz, soft accompaniment, detuning/calibration, adjacent keys, harmonic-only single notes, noise, actual synthesized app audio, rolled input, repeated-chord protection, and held-key colors. `--benchmark-chords` reports the combined analysis cost. Octaves and very unequal volumes can remain acoustically ambiguous; play individual keys if a chord stalls. Real-piano testing is needed to tune these heuristics further.


## Practice without demonstrations

Choose **Practice only** in the practice-mode control, then tap Practice. It starts listening immediately without playing the passage. Correct completion wraps to the first note in the selected passage and keeps the microphone active; with no selection it repeats the full song. Rounds increment on each completed loop. The same hand filter, chord recognition, ties, wrong-note feedback, and release/fresh-attack protection apply, including single-note selections. Pause/Resume preserves the position and continues listening without a demonstration. Restart begins the selection again and clears the round counter.

**Listen & play** retains the original demonstration/student alternation. Changing mode during an active lesson cancels the old activity and begins the selected passage in the new mode; switching while paused leaves the lesson stopped until Practice. Editing the passage or selected hands stops the activity as before. Listen remains an explicit standalone preview in either mode, and Loop Listen affects only that preview. Tempo/articulation changes during Practice only do not interrupt microphone practice. Mode choice is session state and is not stored in the song file.

Tests cover direct microphone readiness, rejecting stale demo callbacks, selected-range wrapping, round counts without playback, wrong notes outside the passage, pause/resume, held-chord protection across loops, and switching back to demonstration-first behavior.


## Kids and Classic themes

The **Style** tab switches the whole app between **Kids** (mint canvas, purple accents, rounded lettering, stars and playful keyboard motifs) and **Classic** (warm ivory, forest green, serif headings and restrained borders). Both adapt to the device's light/dark appearance. The selection is stored locally with `AppStorage` under `piano.theme`, independently of saved songs, calibration, or practice progress. No account or network is involved.

Shared theme components style Games, Songs, Calibration, the editor, and import/help sheets. Correct/wrong feedback remains green/red and left/right notes remain blue/purple in both themes. The game places Start listening and Next note before the score; adult styling calls its counter correct notes rather than stars. Calibration uses a conventional overlapping keyboard with the same range and target behavior. Theme changes do not replace view identities or reset the song library. Dynamic text, accessible theme-selection labels, and Reduce Motion are supported; no animated artwork or external images are loaded.

Debug-only visual launch options: `--theme-kids` / `--theme-classic`, with `--preview-appearance`, `--preview-songs`, `--preview-song-editor`, `--preview-calibration`, or `--preview-calibration-active` as needed. Theme overrides are temporary and do not write the saved preference. Themes have been visually checked in the iPhone simulator in light/dark appearances, including the score, editor, chooser, and calibration keyboard. Musical recognition and progression retain their command-line regression suite.


## Listen & play: complete-round review

There are two modes: Listen & play and Practice only. Restart on error has been removed. In Listen & play the app demonstrates once, then lets the student play the entire passage: a stable recognized nearby wrong note is recorded and advances rather than blocking the passage. Correct notes stay green; wrong targets stay red with the actual heard note beside them. Check/cross markers and accessible row statuses supplement color. A score counts correct required pitches, and a clean pass shows All green. The completed review remains through the next demonstration and clears when the next student turn starts. Pause preserves review results. Changing song, selection, hands, or mode resets them.

Two-hand steps record each hand separately. Correct keys are assigned first; other new stable pitches answer the nearest remaining chord slots, so a wrong right-hand note can be red while the left hand is green. Rolled chords are allowed. Silence, unrecognized input, duplicate held keys, and known ringing tones do not count as additional attempts. Tied note segments share their original attack's result; no extra strikes are required. Additional pitches beyond the required chord slots are ignored, retaining the existing forgiving recognition policy.

Practice only keeps its previous behavior: wait for correct keys, then loop the selected area/full song without demonstrations. Review scores are session-only and are never saved with songs. Tests cover wrong-note advancement, selected boundaries, retained results, clean retries, two-hand/rolled mistakes, all-wrong passes, held-note protection, and pause. Visual preview: `--preview-songs --preview-round-review` (optionally `--preview-all-green`).


## Nearby-note mistake filter

Song grading and piano-key feedback use a two-semitone neighborhood around the currently expected pitches. Correct pitches keep the same cents tolerance; only wrong-note eligibility changes. In Listen & play, stable nearby errors are recorded red and advance as before. Distant pitches do not become attempts, expand the feedback keyboard, or count as errors. Practice only also ignores distant error feedback and still waits for correct keys. Octave mistakes are intentionally ignored by this policy rather than marked wrong or silently accepted as correct.

Each remaining chord slot has its own neighborhood: a pitch near an already-answered bass note cannot be assigned as an error to a distant pending right-hand note. Both correct hands can still be accepted with unrelated noise present. Ignored distant input does not act as silence or rearm a held repeated key. The microphone diagnostics can still report raw detected pitches; the practice score and key feedback are filtered. Nearby background pitches can remain acoustically ambiguous, so this is a false-positive reduction heuristic, not general source separation.

Tests cover both single-/multi-pitch paths, radius boundaries, octave/distant rejection, independent hand neighborhoods, correct chords mixed with noise, practice-only feedback, and held-key protection across unrelated sound.

Games and Songs keep longer guidance in collapsed info cards. Games keeps its microphone level and heard note visible. Calibration saves each measured key immediately; Begin calibration can refresh existing measurements without discarding skipped keys. Save/load errors are shown in Calibration.

During active Games/calibration listening and Songs playback/practice (including the demonstration-to-listening handoff), the visible foreground screen disables automatic locking. Stopping, pausing, leaving the screen, or making the app inactive releases that activity's request. Manual locking and system interruptions remain under iOS control. Debug launch --verify-screen-awake checks the actual UIKit idle-timer flag, overlapping activity ownership and cleanup in the simulator.
