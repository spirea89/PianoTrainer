# Sheet photo to editable song

Open **Songs → Import song → Photo with ChatGPT**, copy the prompt, and attach your photo in ChatGPT. The prompt requests the complete JSON directly in one `json` code block, with no downloadable file. Tap the code block’s **Copy** button in ChatGPT, then return to **Songs → Import song → Paste JSON → Paste → Review**. **From Files** remains available for existing JSON files. Import opens a new editor draft with review comments. Check notes and rhythms against the photograph, preview it, then Apply. Cancel leaves the library unchanged.

Photograph the page upright and flat, with good light and all staff lines visible. A separate close photo of each page works better than a distant spread. Both hands can be represented with hand labels, simultaneous notes, and ties for held pitches. The app does not perform camera recognition or upload photos itself.

## Version 2 format

```json
{
  "version": 2,
  "title": "My melody",
  "keySignature": "C major",
  "beatsPerBar": 3,
  "staffLayout": "treble",
  "measures": [
    {"notes": [
      {"pitch": "G4", "beats": 1.5},
      {"pitch": "A4", "beats": 0.5, "uncertain": true},
      {"pitch": "G4", "beats": 1}
    ]},
    {"notes": [{"pitch": "E4", "beats": 3}]}
  ],
  "playbackOrder": [0, 1],
  "reviewNotes": ["Check the second note against the photo."]
}
```

Version 2 supports both hands and grouped notes. Version 1 melody files remain importable; new exports use version 2 so older apps reject them instead of silently omitting the left hand.

- Scientific pitches use middle C = C4, within A0–C8. Sharps/flats are accepted, including F#4 and Bb4. Pitch spelling is normalized for display; unsupported flat spellings produce a review comment.
- Supported signatures: C major, F major, G major. Supported meters: 2/4, 3/4, 4/4 (`beatsPerBar` 2, 3, 4). Other keys need explicit accidental pitches and a review explanation with a C-major display header. Other meters require a supported excerpt.
- `beats` uses quarter-note units: 0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4. Each note can have optional `syllable`, `restBefore` (same durations or 0), `uncertain`, and `tiedFromPrevious`.
- A tie joins the same pitch and hand in the previous time step, with no rest. The first imported note cannot continue a missing note. Ties sustain during playback, including non-legato, and do not require another strike in practice.
- Optional `staffLayout` is `"grand"` for right-hand treble above left-hand bass, or `"treble"` for one right-hand staff. The in-app prompt detects and explicitly supplies it. Older files infer it from hand labels. A grand staff stays visible even during a resting hand. Left-hand notes always enable both staves.
- Optional `leftHandClef` is `"treble"` or `"bass"`. Match the printed lower clef, independently of the hand. It defaults to bass for older files. Beginner scores may use treble on both staves. Absolute pitches and octaves never change when the clef changes.
- Optional `hand` is `"left"` or `"right"`; older files without a hand default to right. Optional `chord` is an array of simultaneous tones, such as `[{"pitch":"C3","hand":"left","tiedFromPrevious":true}]`. Each tone has a pitch, hand, and optional tie. Maximum eight distinct pitches per step, including the main pitch. Duplicate keys are rejected.
- All pitches in a step share its duration. For unequal rhythms, split into steps at every onset/release and tie each held pitch separately. A tie on the main note applies only to its pitch, not the whole chord. Chord-tone ties apply individually. Thus a left-hand bass can sustain across changing right-hand notes without a fresh attack. This also applies when importing from ChatGPT; use the updated in-app prompt.
- Microphone practice attempts simultaneous pitch recognition and also accepts required keys individually in any order. Slight hand timing differences are allowed. Listen plays them simultaneously. Exact onset timing and extra-note accuracy are not strictly graded; ambiguous octaves can be played separately.
- A measure may have a trailing `rest`. Rest-only measures are currently unsupported; consolidate silence into an adjacent supported rest, or import a shorter excerpt. No silent omissions should be made during transcription.
- Optional `playbackOrder` contains zero-based measure indices for repeats. Omit it to play written bars in order. Optional `reviewNotes` hold uncertainty comments.
- Limits: UTF-8 JSON, 1 MB, 128 measures, 256 written notes, 512 played notes, 256 playback-order entries, 256 total played beats including rests. Split longer music into parts. Invalid files show an error without replacing the current song.

The app imports data only; it does not execute content or follow URLs in the file. Imported songs are saved locally when you tap Apply. They remain after backgrounding and relaunching the app. Keeping the JSON externally provides a separate copy.

## Examples

`Examples/christmas.pianotrainer.json` is the corrected complete two-hand built-in example from the original photograph. `o-brad-frumos-opening.pianotrainer.json` contains the pickup and first two full bars only; `silent-night-opening.pianotrainer.json` contains the first four bars only. Both photo examples are manually transcribed right-hand excerpts for reviewing the workflow, not complete scores.


`Examples/two-hand-exercise.pianotrainer.json` is an original short exercise demonstrating a held left hand under a moving right hand, followed by a simultaneous ending. It can be imported and edited like any other song.


For piano grand-staff photos, the prompt aligns both staves within each measure; it does not concatenate them. The app displays held notes with their reconstructed written durations independently on each staff. In particular, a dotted-half bass note below several melody notes appears once as a dotted half, while its audio sustains across those melody steps.
