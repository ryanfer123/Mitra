# Fiever engineering review for Mitra

Reviewed [Jai Bhasin’s Fiever](https://github.com/jaibhasin/fiever/tree/46ab3397a140234fceb96059651ef57ef60cd7f0) at 46ab339 and sampled the [71-second demonstration](https://youtu.be/C1jlng919O8). The reference lives under `.reference/fiever` and is excluded from the Mitra project’s Git tracking. Paths below start at that checkout.

## Product decision

Keep the assistant general purpose. Give the notch one job during a conversation, showing whether the assistant is listening, thinking or speaking. Let the answer live in its own window. The demo shows why this matters when a Tokyo itinerary needs a map and day cards while a separate interaction needs job progress and history. Mitra currently puts both input and results in the same panel.

The strongest differentiation is a conversation that carries language and context across real desktop actions. Fiever already uses Sarvam for recognition and synthesis. Its design document promises matching the input language, and the repository includes a Hinglish engine example. The runtime prompt in `helper/src/prompt.ts` explicitly asks for English, `helper/src/opening.ts` requests English openings, and `helper/src/speech/sarvamVoice.ts` sets en-IN. Test all three stages together. A saved multilingual example establishes rendering capability only.

## A request from start to finish

| Stage | Code to inspect | Behavior worth preserving |
| --- | --- | --- |
| Invocation | app/Sources/FieverCore/HotkeyTracker.swift, NotchGeometry.swift and app/Sources/Fiever/NotchPanel.swift | Distinguish a deliberate hold from an accidental tap using 300 ms. Position relative to the active display and camera cutout. Support external displays. |
| Session | app/Sources/FieverCore/TurnMachine.swift and app/Sources/Fiever/AppController.swift | Represent listening, thinking, speaking and idle explicitly. Tag replies with a turn ID. Stop playback and discard late events when interrupted. |
| Context | app/Sources/Fiever/ScreenCapturer.swift, MarkerPanel.swift and docs/privacy.md | Associate screen regions with the spoken question. Fiever describes up to five screenshots and app exclusions. Mitra currently performs local OCR only on a manual selection. |
| Process boundary | app/Sources/Fiever/HelperProcess.swift and helper/src/protocol.ts | Swift handles macOS interactions. A Node helper exchanges newline-delimited JSON over pipes. Keep logs off the protocol stream. |
| Recognition | helper/src/speech/sarvam.ts | Saaras v4, automatic language, codemix, manual endpointing and 16 kHz linear PCM. Treat these as settings of this commit. Verify provider support before adopting them. |
| Reasoning | helper/src/turn.ts, models/catalog.ts and abilities/index.ts | GPT or Claude selects typed tools. The runner defines round and call limits, a bounded wait for screen context and a separate opening line for slower drawings. A Sarvam reasoning adapter needs its own tests for streaming, tool arguments, errors and cancellation. |
| Speech and visuals | helper/src/reply.ts, speech/sarvamVoice.ts, app/Sources/Fiever/VoicePlayer.swift and panel/src/pacer.ts | Split spoken lines from drawing statements. Generate speech ahead, play in order and release graphics when playback reaches their line. Bulbul v3 or v4 Flash is selected by speaker name and returns 24 kHz PCM. |
| Rendering | panel/src/main.ts, library.ts, sanitize.ts and panel/vendor/README.txt | A WKWebView hosts an OpenUI renderer with a vendored openui-threejs 0.1.2 bundle and extra cards. Named parts can change in place. Model output enters a renderer, never an arbitrary script execution path. |
| Actions | app/Sources/FieverCore/ActionPolicy.swift and app/Sources/Fiever/WidgetDesk.swift | Swift evaluates concrete actions before running them. Widget IDs let follow-ups move, resize or close existing answers. Keep file changes tied to a reviewable list of source and destination paths. |
| Longer tasks | helper/src/jobs/manager.ts and history/store.ts | Track background work independently from the foreground response. Each job has cancellation and ownership checks so an obsolete run cannot overwrite its replacement. |

## First end-to-end scenario

1. Ask “Downloads mein sabse zyada space kya le raha hai?” Compute totals from file metadata locally. Keep file names on the Mac unless the user selects them as context.
2. Show category bars and highlight each one as its sentence starts. Let the user interrupt and drill into a category.
3. Ask “Sirf PDFs dikhao” and retain the original directory and results. Switch to English on request while keeping the document selection.
4. Ask to organize the selected files. Show a proposed move list, handle collisions and require confirmation. Record completed moves so interrupted operations can be recovered.

Mitra’s current local slice covers folder totals, expandable categories, Finder reveal and speech cues. The conversation, automatic language choice, independent answer windows and move workflow remain implementation work.

## Verification

| Reference check | Result |
| --- | --- |
| Swift package including Vision OCR | 274 passed. The real-picture OCR test took 61.665 s. A separate run excluding it passed 273 in 2.145 s. |
| Helper | 881 tests passed in 42 files after allowing local loopback for mock servers. |
| Panel | 115 tests passed in 10 files. |
| TypeScript | Both projects passed tsc --noEmit. |

These are Fiever’s tests. They ran with Swift 6.4.4 and Node 22.19.0 on this Mac. Fiever specifies Node 24+ for the helper. Use the declared runtime for a packaged build. The initial npm installs used locked dependencies with install scripts disabled. No live provider conversation was tested. The observed OCR delay motivates a cancellable screen-context deadline in Mitra.

The root LICENSE is MIT and credits Jai Bhasin. Preserve the notice with reused code and check the separate vendor license for renderer distribution. The current Mitra implementation uses native SwiftUI and Apple speech APIs.

