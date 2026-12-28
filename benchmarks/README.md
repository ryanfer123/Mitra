# Mitra response times

Run `node script/latency.mjs` from the project root with the project's local Sarvam configuration and helper dependencies installed. This uses paid recognition, generation and speech requests. No physical microphone or screenshots are used. The English samples run sequentially with fresh conversation context for each, in one helper process. Local generation of each question's audio is outside the clock. The live services vary, and synthesized inputs are regenerated. The short prompts in the script identify each row by index.

## Native performance

Run `./script/native-performance.sh` from the repo root on macOS. It builds MitraCore in release mode and runs local checks without launching Mitra, capturing the screen or contacting a provider. Use `--scratch-path "$PWD/build/perf/optimized"` for a separate Swift build directory.

Each microbenchmark runs once to warm up and reports the median of 15 timed trials. The icon check draws a synthetic toolbar, then times locating Home among two or twenty candidate controls. This includes cropping, grayscale conversion and matching. Screen capture, Vision text recognition and initial symbol rendering are outside the timer. The helper checks measure line assembly from bytes, excluding pipe I/O, JSON decoding and audio playback.

The script also runs the Mac client against simulated sign-in and gateway responses during a blocked account lookup. It checks early delivery, compatibility with older gateways, quota errors, interrupted streams and disabling hosted answers. Run `node --test cloud/server.test.mjs` for the gateway checks.

The table shows the median of three runs per version on the same Apple silicon Mac with Swift 6.4.4. The runs alternated the order of the two release binaries. Other development tasks were running, so absolute times can vary.

| Local operation | Before (ms) | After (ms) |
| --- | ---: | ---: |
| Match 2 controls | 5.049 | 0.918 |
| Match 20 controls | 48.287 | 9.263 |
| Assemble a 256 KiB line in 4 KiB chunks | 38.146 | 0.118 |
| Split a batch of 512 short lines | 0.180 | 0.079 |

The matcher now counts overlapping bits in 32 rows instead of building sets for each comparison. The helper reader searches only newly received bytes for line breaks. These measurements cover individual operations and cannot predict the time to complete a Cowork task or hear a reply.

## Physical microphone trials

Run `node script/live-timings.mjs` to review the ten most recent microphone requests in the macOS timing log. No provider requests are made. Timing starts on release of Control + Option. A missing entry means the app did not record that event. Serial numbers restart with each process.

| Trial | Queued | Transcribed | First drawing data | First widget frame | Player start | Reply caption | First buffer played |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Japan question, baseline | 187 | 300 | — | — | 1099 | — | 1465 |
| Water model, baseline | 172 | 288 | 289 | 717 | 657 | — | 1016 |
| Repeat session, first recorded turn | 88 | 384 | — | — | 2080 | 2080 | 2155 |

All values are milliseconds. The tester heard both replies in both sessions and confirmed captions in the repeat session. Only one repeat turn was logged. Its caption update and player start occurred in the same millisecond. The first audio data arrived at 2036 ms. These trials do not establish an overall speedup. Hardware speaker onset was not measured. Compare player start across builds because the new callback measures a smaller initial audio buffer of up to 20 ms. The microphone now waits 35 ms when quiet for at least 150 ms and otherwise waits 120 ms to keep the final syllable.

An intermediate build registered the launcher in 2092 ms. Its helper took 69813 ms, with 69479 ms spent reading local configuration. After deferring web views, three observed launcher times were 1442, 3258 and 983 ms. The helper reported ready in 2250, 3245 and 1118 ms respectively. Launcher time starts at native app initialization. Helper time starts at the process launch attempt. These clocks overlap. The large configuration delay can still recur.

On the next build the launcher registered at 913 ms, but the 90-second helper check timed out. A process sample showed the helper blocked in a file open. A manual helper restart completed in 5690 ms. The app now retries a stalled, idle startup once after 12 seconds. It cancels that retry after readiness or a user request. Timing spans both attempts. The next build registered the launcher in 938 ms and the helper in 2212 ms, so it did not exercise the automatic retry. These timings do not prove that the underlying file delay has been resolved.

The motor now has an authored geometry path. In a typed trial the first drawing arrived at 61 ms, player start at 643 ms and first widget frame at 858 ms. A marked winding changed colour with a first frame at 82 ms. A later motor request from the Visuals menu delivered the drawing at 55 ms, first frame at 603 ms, player start at 1883 ms and first caption update at 1884 ms. The current synthetic benchmark also includes a separate generated bicycle gear assembly.

## Earlier simulated measurements

Milliseconds from simulated key release. The script streams 16 kHz synthetic speech in real time, waits a fixed 120 ms for trailing sound, then ends the turn with screen sharing off. The helper runs on Node 22.19 with Saaras v4, Sarvam 105B Conversations and Ishita. The benchmark excludes application startup, physical capture, audio hardware latency and WebKit presentation. The app was rebuilt and the water model was also checked visually on macOS using typed input.

| Request | Playable audio before | Playable audio after | First drawing command before | First drawing command after | Preview eligible after |
| --- | ---: | ---: | ---: | ---: | ---: |
| Capital of Japan | 1014 | 857 | — | — | — |
| Fruit table | 868 | 786 | 655 | 559 | 560 |
| Tallest mountain | 738 | 658 | 682 | — | — |
| Water molecule | 738 | 824 | 643 | 270 | 273 |
| Capital of France | 786 | 633 | — | — | — |
| Tea and coffee table | 854 | 782 | 631 | 493 | 493 |
| Electric motor, additional trial | — | 720 | — | 685 | 685 |

The six paired prompts had median playable audio of 820 ms before and 784 ms after. The three fact prompts went from 786 to 658 ms. The two tables went from 861 to 784 ms. One run per prompt is too small to separate network variation from the effect of code changes. All seven final requests completed. See [before](before.jsonl) and [after](after.jsonl). The final run added preview, label and material diagnostics and the motor trial. No question was served from a saved answer.

- `playable` uses the native player's 150 ms PCM buffer threshold or the end of a shorter line. It can include an introductory line. The original water response began with an introduction and its main answer audio arrived at 1164 ms. The new water response went directly to the answer at 824 ms. Its helper completion took 2311 ms versus 1455 ms originally.
- `draw` can be just a root instruction. `preview` tests the panel's real Pacer on incoming statements, assuming a ready primary window. It records eligibility for the first solid or table, not a painted frame or complete scene. Previously the panel waited for speech. The table programs arrived at 655 and 631 ms but were gated by audio until at least 868 and 854 ms. The new previews precede playable audio by 226 and 289 ms.
- The three factual prompts and two comparisons used shorter instructions when recognized as standalone. Direct 3D scenes can skip the competing introduction. Water, carbon dioxide and methane have local geometry based on [molecular structure](https://openstax.org/books/chemistry-2e/pages/7-6-molecular-structure-and-polarity), with live narration. The electric motor used generated geometry and took 4096 ms to finish streaming. Its accuracy was not visually assessed.
- `done` is the end of helper output, not the end of playback. The 3D renderer reveals detail over time. Generated shapes and table formats vary. One intermediate trial produced cards for a table request. The final two tables had Table statements.

## Comparison and remaining gaps

The [Fiever demo](https://youtu.be/C1jlng919O8) marks the Tokyo segment 4×. Its progressive map, day cards and photo loading are useful interaction references. The [upstream timing notes](https://github.com/jaibhasin/fiever/blob/main/docs/speed.md) report 1.1–1.2 seconds to first sound on three short questions with a different model and voice. That does not establish a head-to-head result. The cloned source at 46ab339 gates widget visibility on the spoken line in DrawingPanel and paces individual parts in panel/src/pacer.ts. Mitra now allows a first preview in the primary window and keeps subsequent detail tied to speech.

## Packaged helper and desktop checks

Run `node script/latency.mjs --app` after building. The [packaged run](packaged.jsonl) used the built module and the same seven synthetic inputs. This run preceded the final duplicate-geometry filter and explicit language instruction for generated scenes. All seven completed. For the six prompts present in the original baseline, median playable audio was **712.5 ms** vs **820 ms** originally. With the extra motor trial, median playable audio was 762 ms. Each row is a single observation. Network and generation variability are substantial.

| Request | Playable audio (ms) | First eligible preview (ms) |
| --- | ---: | ---: |
| Japan | 776 | — |
| Fruit comparison | 762 | 522 |
| Tallest mountain | 639 | — |
| Water | 594 | 243 |
| France | 663 | — |
| Tea and coffee comparison | 1078 | 732 |
| Generated motor | 916 | 718 |

Water used local geometry and two corresponding sentences with live speech synthesis. The tea and coffee result was slower than the 854 ms original measurement. The motor included repeated declarations. The subsequent filter drops consecutive identical definitions of the same named 3D part.

### Desktop observations

The following are individual typed requests from the macOS app, timed from submission. The first two rows were tested on intermediate builds. The next three shared one packaged process. The last row was a fresh launch with the final prompt and duplicate declaration filter. The frame event follows two animation callbacks in a visible WKWebView, a proxy for a paint opportunity. It does not guarantee that every label, photo or pixel is on screen. Player start measures the audio engine. Buffer completion records the first played buffer callback. Neither measures physical speaker onset.

| Typed request | First widget frame (ms) | Player start (ms) | First buffer complete (ms) |
| --- | ---: | ---: | ---: |
| Oxygen colour edit, first trial | 173 | 435 | 810 |
| Tokyo itinerary | 2006 | 847 | 1238 |
| Generated motor | 1050 | 792 | 1172 |
| Water | 272 | 767 | 1134 |
| Oxygen colour edit | 103 | 555 | 912 |
| Generated motor, final repeat | 2938 | 1839 | 2082 |

The Tokyo trial produced four spoken days and six numbered pins for eight stops. Two uncertain locations were left as text. A subsequent change ranks exact and accent-insensitive matches first. The generated motor contained visible solids and labels, but the voice used Hindi for an English question. The direct scene prompt now specifies the target language at the end. The repeat produced spoken English and six visible labels. It was slower, with drawing instructions arriving at 645 ms but the first frame callback at 2938 ms. This test checks rendering and language, not mechanical accuracy. The water model had the correct two bonds and the recorded English output described one oxygen and two hydrogens. The user confirmed interruption and recolouring by voice on an earlier build. The timing log during that check contained typed turns only. There is no physical key-release-to-speaker measurement.

### Startup

In a controlled debug launch with a 10-second delay injected into local account loading, the launcher was ready at 12.37 s before and 1.55 s after moving the lookup off the main thread. These were single observations with the helper, global shortcuts and onboarding disabled. The launcher can open while direct accounts are still loading. Use `node script/live-timings.mjs` to inspect launcher, helper and account timings separately. Each timer starts at the beginning of its own operation.

### Hosted voice

A local test used the gateway with simulated Supabase and Sarvam responses. The first sentence and the start of the next arrived at 120 ms, with another 900 ms before completion. Across three runs per version, the median time from the submitted text to the Mac speech synthesizer's first start callback dropped from 1,036 ms to 129 ms. Median response completion was 1,035 ms before and 1,029 ms after. Audio was silenced. These figures exclude microphone input, transcription, production network latency and speaker output. A single sentence can still take the entire generation time.

The live timing script shows hosted turns separately from direct microphone turns. Hosted timing begins after transcription and records the first sentence, speech start callback and completion. When on-device transcription already has text and fresh input has stayed quiet for at least 180 ms, releasing the shortcut allows a 35 ms audio tail. Active speech or uncertain input keeps the 120 ms tail.

### Earlier helper measurements

In two isolated launches on this external drive, Node started the original helper in 735 and 603 ms, and the bundled helper in 104 and 109 ms. These launches excluded normal desktop configuration loading. An actual packaged launch took 67,323 ms before the helper was ready. A sample found the process blocked in a file open. After inlining the renderer grammar, two startup times were 3,171 ms and 10,919 ms, of which 3,007 ms and 10,776 ms were local configuration reads. The last launch of that build took 4,069 ms, including 3,931 ms for configuration. The original long delay cannot be attributed to one file with certainty. Report startup separately from warm requests. Cold response outliers reached 21,358 and 20,309 ms to player start when questions were submitted before ready.

Screen matching and clipping have automated tests. A full screen explanation with macOS permissions, independent measurements of microphone and speaker latency and a matched Fiever comparison are still unverified.
