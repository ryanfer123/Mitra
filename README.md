<p align="center">
  <img src="docs/images/icon.png" width="96" alt="Mitra app icon">
</p>
<h1 align="center">Mitra</h1>
<p align="center">
  Ask a question from any Mac app. Hear the answer, follow live captions, or turn a 3D model to see how it works.
</p>
<p align="center">
  <a href="https://mitra-mac.vercel.app/#demo"><strong>Watch the demo</strong></a> ·
  <a href="https://github.com/ryanfer123/Mitra/releases/latest"><strong>Download for Apple silicon</strong></a> ·
  <a href="docs/releases/0.4.0.md">Release notes</a> ·
  <a href="#mitra-cloud">Mitra Cloud</a> ·
  <a href="#development">Build from source</a>
</p>

<p align="center">
  <img src="docs/images/mitra-home.png" width="760" alt="Mitra launcher with a question field, microphone, folder scan, text capture, clipboard and Visuals menu">
</p>

[![Watch the Mitra demo showing a Mumbai itinerary with a map and two day cards](site/poster.jpg)](https://mitra-mac.vercel.app/#demo)

[Watch the 72-second walkthrough](https://mitra-mac.vercel.app/#demo) · [Open the MP4](https://mitra-mac.vercel.app/mitra.mp4)

The walkthrough combines staged desktop scenes, native sample screens and Mitra’s 3D renderer. It shows a Mumbai itinerary, an edit to a water molecule, two background jobs, voice selection and an explanation in Hindi. Timing is edited.

## Your first minute

On **macOS 26 or later**, open the [latest release](https://github.com/ryanfer123/Mitra/releases/latest), download the DMG and drag Mitra into Applications. Launch it from Applications. Mitra lives in the menu bar. The app includes Node and works without a development setup.

This build is ad hoc signed and has no Apple notarization. macOS may block a downloaded copy. [Apple’s guidance on downloaded apps](https://support.apple.com/en-us/102445).

| To do this | Use |
| --- | --- |
| Ask from another app | Press **⌥ Space**, type a question and press **Return**. |
| Ask by voice | Hold **⌃ Control + ⌥ Option**, speak and release. Hold again to interrupt. |
| Edit a transcript before sending | Click the waveform in the launcher. |
| Move or copy a caption | Drag the text or click **Copy** during playback. |
| Stop a response and dismiss widgets | Press **Esc** or use the stop control. |

<p align="center">
  <img src="docs/images/mitra-dictation.png" width="680" alt="Listening indicator at the notch and a movable transcript reading Explain Saturn in Hindi">
</p>

## Choose a voice

Open **Settings → Voice**. Search for a speaker or style. Click the play button to audition a sample, then select the name to use it. The hackathon demo uses Sarvam’s latest TTS model. The expressive option appears on separately enabled installations. The installer includes no provider credentials or private model configuration.

<p align="center"><img src="docs/images/mitra-voice.png" width="465" alt="Voice settings with a selected speaker, preview controls and a searchable list of styles"></p>

## Explore in 3D

Choose **Visuals → Earth and Moon**. Drag to rotate, scroll to zoom and choose **हिन्दी** to switch the explanation. The six built-in lessons cover Saturn, Earth and Moon, an electric motor, water, methane and carbon dioxide. They work offline with the voices installed on your Mac.

| Electric motor | Water in Hindi | Earth and Moon |
| :---: | :---: | :---: |
| [![Cutaway showing the motor shaft, winding, rotor and stator](docs/images/motor.png)](docs/images/motor.png) | [![Water molecule with oxygen and hydrogen labeled in Hindi](docs/images/water-hi.png)](docs/images/water-hi.png) | [![Earth and the Moon with a schematic orbital path](docs/images/orbit.png)](docs/images/orbit.png) |
| See how the rotor turns. | Inspect the bent molecule. | Follow the orbit. |

Drag a visual by its handle. Resize it from the lower-right corner or use the diagonal arrows to fit it again. In a direct Sarvam session, select the pencil and circle a part. An orange outline confirms the selection. Ask **“Make this green.”** The assistant receives the selected part reference. Unmatched ink stays on the widget.

## Things to try

| Ask Mitra | What happens | Requires |
| --- | --- | --- |
| “Open Calculator” or “Safari kholo” | Opens an installed app. | Local commands |
| `Chart sales: Jan 32, Feb 48, Mar 41, Apr 67` | Plots your values in a floating chart. | Local commands |
| “Explain my screen” | Summarizes recognized screen text on the Mac. | Screen access and Apple Intelligence |
| “Explain rainbows in Tamil” | Answers in the requested language. | Approved hosted access or a personal Sarvam key |
| “Draw a 3D water molecule” then “Make the oxygen blue” | Updates the selected atom during the conversation. | Personal Sarvam key for edits |
| “Plan four days in Tokyo with a map and photos” | Builds day cards, pins matched stops and adds available photos. | Direct online tools |

**Scan folder** shows file sizes. **Capture text** runs local OCR on a selection. **Read clipboard** reads copied text aloud. With Apple Intelligence available, general questions can use Apple’s on-device model. **Follow up** uses excerpts from up to two previous local exchanges. **New chat** clears that context.

## Mitra Cloud

<p align="center">
  <img src="docs/images/mitra-welcome.png" width="42%" alt="Welcome window with shortcuts, Saturn demo and Sarvam setup">
  <img src="docs/images/mitra-cloud.png" width="46%" alt="Mitra Cloud settings with sign-in, account creation and a shared examples library">
</p>

Open **Settings → Cloud**. Each feature is optional.

- **Shared library.** Select **Load examples** to fetch published prompts through Render. Select one to edit it in the launcher. Only **Return** submits it. The examples also appear under **Visuals** for the rest of the session.
- **Private settings.** Create an account, confirm your email and sign in. **Save to cloud** stores your model and voice choices in Supabase. **Restore on this Mac** applies those choices on another Mac. Sign-in lasts for the current app session.
- **Hosted Sarvam.** Approved accounts can enable **Use hosted Sarvam for questions** without supplying a personal provider key. The gateway sends only the current text question to Sarvam 105B Conversations. Each question stands alone. The default allowance is 10 requests per UTC day. Approval is manual.

The gateway runs on Render’s free tier and may take time to wake up. Supabase stores published examples, account information, the two preferences and a daily usage counter for approved accounts. The gateway does not save question text or answers. [Cloud setup and access controls](docs/cloud.md).

### Direct Sarvam and privacy

For live Sarvam transcription, Bulbul speech, conversational visual edits and desktop tools, add your own key under **Settings → Accounts**. Direct voice sessions can send audio, questions, relevant tool results and reply text to Sarvam. Usage may incur charges. The installer contains no Sarvam key.

For local dictation, grant Microphone and Speech Recognition. Accessibility enables broader keyboard handling. Without it, global Escape may be unavailable. Right-click the waveform for a microphone test. For screen tools, allow Screen Recording or use **Visuals → Explain a window…** when macOS offers a picker. Screen summaries stay on the Mac. A spoken command can still go through the configured transcription provider.

## Development

Use Xcode with Swift 6.2 or later, Node 24 and npm on macOS 26 or later. The active Swift target is in [app](app/), the assistant runs in [helper](helper/), and [panel](panel/) renders the visuals.

```sh
./script/build_and_run.sh --verify
swift test --package-path app
(cd helper && npm ci && npm run typecheck && npm test)
(cd panel && npm ci && npm run typecheck && npm test)
node --test cloud/server.test.mjs
```

The development bundle uses your installed Node path and can reference an ignored local `.env` containing `SARVAM_API_KEY`. Rebuild after moving the checkout or Node. The release script excludes that development configuration. Provider tests use simulated responses and local loopback servers.

Run `node script/live-timings.mjs` to inspect local startup and voice timings. The [benchmark guide](benchmarks/README.md) describes what each event measures.

<details>
<summary>Build and verify the installer</summary>

On Apple silicon with Python 3 installed, run the following from the repository root.

```sh
./script/release.sh
./script/verify-release.sh
```

The scripts check the pinned Node archive, build the app, mount the DMG and copy it to a temporary folder. They verify the signature, start the helper with a clean home directory and render native previews. Find the DMG and SHA-256 file in `build/`.

</details>
