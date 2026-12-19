# App Store release preparation

Working release: PianoTrainer 1.0.0 (1), free, iPhone and iPad, iOS 17+.

The 1024px opaque AppIcon is included in Assets.xcassets. PrivacyInfo.xcprivacy declares no tracking or collected data and the app-only UserDefaults reason CA92.1. Style > Privacy describes actual local storage and optional external ChatGPT use. Listing copy is in listing.json; null URLs must be filled with verified live pages before submission.

## Release steps

1. Register com.spirea.PianoTrainer on the existing Apple team and create the App Store Connect record, SKU pianotrainer-ios-001.
2. Archive Release for a generic iOS device. Export through Xcode Organizer > Distribute App > App Store Connect, then upload and wait for processing. Do not upload simulator or unsigned archives.
3. Test the processed build through TestFlight on a real piano: microphone permission/recovery, both hands, calibrated and standard tuning, saved songs and calibration after relaunch, and both themes. Simulator screenshots do not verify acoustic recognition.
4. Provide a live support page with a monitored contact route and a public privacy policy. The privacy policy must reflect the optional external ChatGPT flow and distinguish local storage from data collection.
5. Upload genuine iPhone and iPad screenshots, complete age-rating questions based on the actual app, app privacy (no data collected for this version), content-rights declarations, review contact details, and free pricing/availability. Do not choose the Kids Category merely because the app has a Kids visual theme.
6. Confirm distribution rights for the built-in arrangement transcribed from the supplied sheet before public release; the traditional tune and a particular printed arrangement can have different rights. Use an original or licensed arrangement if necessary.
7. Submit the tested build for review with manual release. Nothing is publicly released just by uploading a TestFlight build.

## References

- https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/
- https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/
- https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/
- https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api

## Prepared 14 December 2026

- App record created: https://appstoreconnect.apple.com/apps/6847136060/distribution
- Public name: PianoTrainer: Play & Learn (PianoTrainer alone was unavailable).
- Bundle ID registered on the existing team. Signed Release archive built with Xcode 27.2.
- Version 1.0.0 (build 1) exported and uploaded successfully to App Store Connect. Upload confirmation logged in /tmp/piano-testflight-upload.log; archive at /tmp/PianoTrainer-1.0.0.xcarchive. These temporary paths are local working artifacts, not versioned backups.
- Store description, keywords, review notes, support URL and manual release selected and saved in the draft listing.
- Public privacy/support HTML documents published to the existing main-branch GitHub Pages site (without changing the existing web app). Source copies are here for future maintenance.
- Genuine simulator screenshots in Screenshots/iPhone and Screenshots/iPad; capture uses the real UI, with debug launch flags only to select screen/theme and reset the built-in song. No simulated grading outcomes are shown.
- Still required before public submission: screenshot upload, age-rating questionnaire, categories/availability, review contact details, confirmation of arrangement rights, and real-instrument TestFlight testing. The listing is not submitted for public review.

- Apple processed build 1.0.0 (1); status Ready to Test. Internal group PianoTrainer testing has this build and one owner-account tester, invitation status Invited. Automatic build distribution is disabled. No external testers were invited.
- The user approved Apple's privacy declaration; Data Not Collected is published with the live policy URL.
- Free pricing ($0.00 base price with zero-price equivalents across storefronts) confirmed in App Store Connect. Country availability is still unset; public release remains manual and the version is Prepare for Submission.
- TestFlight group: https://appstoreconnect.apple.com/teams/2649601a-ef09-4d4b-904d-a8b41c04dbf1/apps/6847136060/testflight/groups/43a8adda-7ca1-486a-a1f4-4f93197bf27a/builds

## Build 2

Version 1.0.0 (2) adds the realistic grand piano icon and disables automatic screen locking during active foreground Games/calibration listening and Songs playback/practice. Pause/stop, navigation, inactive/background scenes, errors and interruption cleanup restore normal Auto-Lock. Manual locking remains possible. The screen-awake coordinator has an actual UIKit runtime verification via --verify-screen-awake in Debug.

The owner reported a successful real-piano test of build 1 except for automatic screen locking. TestFlight exposes installations/sessions/crashes and manually submitted feedback; the app does not record piano audio, played-note history or a test checklist.

Build 2 export/upload succeeded; Apple reports Binary State Validated. The screen-awake UIKit runtime check passed. The owner install of build 1 is visible in TestFlight; detailed session/crash/feedback metrics had not populated when checked.
Build 2 is now assigned to PianoTrainer testing (one existing owner tester); App Store Connect shows Testing. The owner can update through TestFlight and verify no automatic locking during practice beyond the normal device Auto-Lock interval.

## Build 3

Version 1.0.0 (3) changes the photo transcription prompt to request complete inline JSON in one fenced json code block with ChatGPT’s Copy button, instead of a downloadable file. In-app instructions now lead directly to Paste JSON → Paste → Review. Includes the build 2 screen-awake fix and realistic piano icon. Signed Release archive succeeded; import regression and simulator build checks passed before packaging.
Build 3 uploaded successfully, finished Apple processing, and is assigned to PianoTrainer testing. App Store Connect shows Testing for 1.0.0 (3); the existing owner tester can update through TestFlight. No public review submission or release was performed.

## Build 4

Version 1.0.0 (4) makes Practice only use the same nearby-attempt grading and noise filtering as Listen & play. It advances on nearby mistakes, displays green/red grades, and loops without demonstrations. Recognition regression tests and the simulator build passed; the signed Release archive and App Store Connect upload succeeded. The owner confirmed testing passed.

All nine owner screenshots are retained for the matching 1170 × 2532 iPhone slot, with three 1206 × 2622 iPhone screenshots and two iPad screenshots attached to the version draft. The owner confirmed distribution permission for the included arrangement and requested worldwide availability where Apple permits. Review contact details are kept only in Apple’s private review form.

Build 4 finished processing and is assigned to PianoTrainer testing (Testing, one existing owner tester). App Store draft categories are Education and Music, calculated age rating 4+, with existing non-trader status. Availability is selected for 174 countries/regions; mainland China is excluded because its required Security Assessment and AI Generated or Synthetic Content information are missing. Add for Review was blocked by automatic approval review pending explicit permission to lift the earlier review hold. No submission or public release was performed.

## Follow sheet — TestFlight 1.0.1 (5)

The owner approved and released 1.0.0 (4) on December 17, 2026; Apple showed Ready for Distribution in 174 countries/regions.

Version 1.0.1 (5) adds Songs > Practice mode > Follow sheet. It wraps the whole score into paper-style systems, supports both hands, and advances on detected notes/chords without pitch grading. Stable recognition, release/attack gating, and a 200 ms strike cooldown prevent held notes and rolled chords from consuming multiple steps. The selected passage or full song loops without demonstrations. Existing pitch-graded modes remain available. Model tests, simulator builds, and a simulator visual check passed; real-instrument testing is needed through TestFlight.

## TestFlight 1.0.1 (6)

Adds tap-to-restart in Follow sheet: a tapped step becomes the new practice/loop start while retaining the selected end. Active listening continues; paused practice resumes from the tapped note. Practice modes now use prominent cards with icons, brief descriptions, and a selected state. Model regression tests, simulator builds, and a simulator visual check passed before packaging.

Version 1.0.1 (6) finished processing and is Testing in the existing internal group. The owner confirmed it works as expected and authorized submission as an update. Submitted to Apple on December 19, 2026; App Store Connect confirmed “1 Item Submitted.” Submission: https://appstoreconnect.apple.com/apps/6847136060/distribution/reviewsubmissions/details/2e8264e4-1854-4ea3-a2df-ae7471bc0037 . Existing screenshots and private review contact were inherited; description, release notes, and review instructions were updated. Manual release and keeping the existing rating remain selected.
