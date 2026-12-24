# Mitra

A macOS desktop assistant built from [Jai Bhasin’s Fiever](https://github.com/jaibhasin/fiever/tree/46ab3397a140234fceb96059651ef57ef60cd7f0). The upstream MIT notice is in [LICENSE](LICENSE). The bundled OpenUI Three.js renderer has a [separate notice](panel/vendor/LICENSE).

## Install on Apple silicon

Download the [private macOS release](https://github.com/ryanfer123/Mitra/releases/latest) for macOS 26 or later. Drag Mitra into Applications. The app includes its own Node runtime. This ad hoc build has no Apple notarization and macOS may block it. See [Apple’s guidance](https://support.apple.com/en-us/102445).

Choose **Visuals → Earth and Moon** or try one of the three molecules, the motor or Saturn. English and Hindi lessons are bundled for offline playback. Online answers and conversational visual edits use your own Sarvam account under **Settings → Accounts**. [Read the release notes](docs/releases/0.2.0.md) for permissions and privacy details.

## Build on a Mac

Use macOS 26 or later, Xcode with Swift 6.2 or later, Node 24 and npm. Run `./script/build_and_run.sh --verify` from this folder. The local build uses the installed Node executable by absolute path. Rebuild after moving Node. The script signs for this Mac and opens `build/Mitra.app`.

To package a private installer, run `./script/release.sh` on an Apple silicon Mac with Python 3 available, then `./script/verify-release.sh`. The scripts check the pinned Node archive, assemble the app from a fixed list of resources, mount the DMG, copy it into a temporary folder, verify the signature and test the helper with a clean home directory. The installer and SHA-256 file are under `build/`.

## Try offline

Hover over the notch or press Option + Space to open Mitra. Click the notch to pin the home open. Use **Visuals → Saturn in 3D** to play the authored Saturn explanation. The home collapses during narration so the widget has room. Reopen it for the transcript, English and Hindi controls, or Stop audio. Narration uses the voices available on this Mac.

Try **Scan folder** to see top-level file sizes, expand a category and reveal a file in Finder. **Capture text** uses macOS screen selection and local OCR. **Read clipboard** speaks copied text. Type `Open Calculator` or `Safari kholo`.

### Hold to talk without Sarvam

Allow Microphone and Speech Recognition for Mitra in macOS Privacy & Security. Hold **Control + Option** until “Speak a command” appears. Say “Explain Saturn in Hindi” or “Open Calculator” and release. The local recognizer uses on-device English where available. Watch the live text near the bottom of the screen. A completed command runs on release. For a chance to edit first, click the waveform instead and submit with Return.

Right-click the waveform and choose **Test microphone with spoken sample** to play a short phrase and see how many partial transcripts arrive. This test never executes the phrase. Headphones, muted speakers or echo cancellation can prevent the microphone from hearing it.

Without Accessibility, Mitra checks modifier state only in other apps. It cannot detect Escape or other ordinary keys in those apps, so long holds of other Control + Option shortcuts may also start listening. Use the stop button on the caption to review without submitting.

## General questions and live visuals

Type a question with **Option + Space** or use **Control + Option**. With no Sarvam setup, general questions use Apple's on-device language model on supported Macs with Apple Intelligence enabled. A floating answer streams in as the model writes. Try “How do rainbows form?” or “Compare trains and flights for a weekend trip.” Choose **Follow up** to ask another question. Mitra includes excerpts from up to two completed local exchanges. Closing the answer or choosing **New chat** clears that context. Voice questions read the result aloud. Typed answers have a **Listen** button.

For an exact local bar chart use `Chart sales: Jan 32, Feb 48, Mar 41, Apr 67`. Provide 2–12 named values separated by commas. The chart parser supports negative values and decimals. This path needs no model. **Visuals** also offers sample questions and a 3D lesson.

The on-device model can make factual errors and cannot look up current information. It only receives screen text after an explicit local request. Its generated content is displayed as text and native symbols and cannot run system commands. Known local commands are handled separately.

## Voice agent

For local development, set `SARVAM_API_KEY` in the project’s ignored `.env` file before building. The build records the file’s absolute path in the app bundle. Rebuild if you move the project. You can also configure Sarvam in Settings → Accounts.

Hold **Control + Option** to stream microphone audio to Saaras v4 and watch the live transcript. Release to submit. To type instead, press **Option + Space**. Try “Show a table comparing apples and oranges by taste and texture. Explain in Hindi.” Mitra can display a visual alongside a spoken answer with captions.

The helper sends general questions and tool results to `sarvam-105b-conversations` and reply text to Bulbul for speech. It infers the speech language from each sentence’s script, so Romanized Hindi can sound English. Automatic screenshot sharing is disabled for this model. Built-in typed desktop commands and explicit data charts run locally.

## Try a conversation

Hold **Control + Option**, speak and release. Press the same keys again during playback to interrupt. **Escape** stops the current answer and dismisses widgets. While **Starting Sarvam…** appears, supported Macs can use on-device English dictation and Apple Intelligence for simple knowledge questions. For the Sarvam demo, wait until that indicator clears.

Drag the bottom caption by its text. The microphone bars track the input level, then the caption shows the sentence as playback starts. Copy saves that sentence to the clipboard. Stop interrupts playback.

Move a visual by its top handle. Drag the lower-right corner to resize it or click the diagonal arrows to fit it again. To ask about a specific part, click the pencil, then click or circle a label or card. Look for the orange outline. Only the part reference goes to the assistant. Unmatched ink stays on the widget. Click the pencil again to clear it.

- Choose **Visuals → Electric motor cutaway**. Try “Pause rotation”, “Reverse the motor” or “Make it spin faster”. Select the **Winding** label and say “Make this green.” The motor is an authored schematic with a rotating magnet assembly. It illustrates the parts and motion without simulating the magnetic field.

- Say “Draw a 3D water molecule.” While Mitra is talking, ask “Make the oxygen blue.” The geometry and narration for water, carbon dioxide and methane come from the same local definitions. Sarvam synthesizes the speech. Try “Draw a 3D methane molecule in Hindi.” Simple English colour changes work on named or labelled solids with a material, without a second chat request. Other objects use generated geometry and can be less accurate.
- Say “Plan four days in Tokyo with a map and photos for each day.” Short, single-city itineraries of one to four days can use the dedicated planner. Apple Maps matches the stops. Partial results keep the day cards, with pins only for matched names. Photos depend on Wikipedia coverage. Opening a route launches Google Maps.
- Type “Point to Settings” to highlight matching words on the display under the pointer. Try “Explain my screen” for an on-device summary with Apple Intelligence. With Screen Recording permission these commands read the display under the pointer. Otherwise macOS asks you to pick one window. Choose **Visuals → Explain a window…** to limit a summary to a single window even with full permission. Mitra excludes its own windows and blocked apps. Screen text stays on the Mac. A spoken command can still go through Sarvam transcription. Follow-ups to the local answer stay local until the card is closed. Use **New chat** to return to ordinary questions.

Run `node script/live-timings.mjs` for the latest microphone turns, startup and screen lookup timings. This reports local measurements without making API calls. See [benchmarks](benchmarks/README.md) for measurement details. The file `~/Library/Logs/Mitra/timing.log` records event names, sequence numbers, input mode and elapsed milliseconds. It contains no prompts, audio or screenshots. The build script waits for the helper's ready event when run with `--verify`.

## Verification

Run `swift test --package-path app`. In both `helper` and `panel`, run `npm ci`, `npm run typecheck` and `npm test`. Some helper tests use local loopback servers. The tests simulate provider responses. A live check still needs a configured provider account.

The original local-only Swift prototype is archived under `prototype/`. The active Swift target is in `app/`.
