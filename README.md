<p align="center">
  <img src="docs/images/icon.png" width="96" alt="Mitra app icon">
</p>
<h1 align="center">Mitra</h1>
<p align="center">
  A Mac assistant that answers by voice and puts maps, diagrams and editable 3D models beside your work.
</p>
<p align="center">
  <a href="https://mitra-mac.vercel.app/#demo"><strong>Watch the demo</strong></a>
  <a href="https://github.com/ryanfer123/Mitra/releases/tag/v0.5.3"><strong>Download 0.5.3 for Apple silicon</strong></a>
  <a href="docs/releases/0.5.3.md">Release notes</a>
  <a href="#mitra-cloud">Mitra Cloud</a>
  <a href="#development">Build from source</a>
</p>

<p align="center">
  <img src="docs/images/mitra-home.png" width="760" alt="Mitra launcher with a question field, microphone, folder scan, text capture, clipboard and More menu">
</p>

## Try Mitra

Mitra is an **Open Initiative** project for the Sarvam Year-End Hackathon. It brings voice, visual answers and Mac actions into the same conversation. You can ask a follow-up without reopening a chat window.

**In a browser** you can [play a bilingual example and copy the Hindi directions](https://mitra-mac.vercel.app/#languages), [compare three cities](https://mitra-mac.vercel.app/#practice-slot) or [explore a sample forecast](https://mitra-mac.vercel.app/#examples). These examples use recordings and local browser controls. The full voice assistant runs on a Mac.

**Apple silicon with macOS 26 or later**

1. [**Download the 0.5.3 DMG**](https://github.com/ryanfer123/Mitra/releases/download/v0.5.3/Mitra-0.5.3-macOS-arm64.dmg), drag Mitra into Applications and open it. The installer includes Node.
2. Practice **Option + Space**, then hold **Control + Option** and release. Practice leaves the microphone off. Choose an offline lesson in English or Hindi, type a question, scan a folder or capture text. To repeat the tour, open **Settings → Practice shortcuts**.
3. For online questions, voice conversations and follow-up edits, [connect Sarvam](#direct-sarvam-and-privacy). [Mitra Cloud](#mitra-cloud) also offers text answers for approved accounts.

<p align="center">
  <img src="docs/images/mitra-welcome.png" width="47%" alt="Practice pressing Option and Space on the first launch">
  <img src="docs/images/mitra-tasks.png" width="47%" alt="Choose a lesson, question, folder or screen capture after practicing">
</p>

The installer is ad hoc signed and lacks Apple notarization. If macOS blocks it, see [Apple’s guidance on downloaded apps](https://support.apple.com/en-us/102445).

| To do this | Use |
| --- | --- |
| Ask from another app | Press **⌥ Space**, type a question and press **Return**. |
| Ask by voice | Hold **⌃ Control + ⌥ Option**, speak and release. Hold again to interrupt. |
| Edit a transcript before sending | Click the microphone in the launcher, dictate, then review the text before pressing **Return**. |
| Move or copy a caption | Drag the text, copy the current sentence or expand the captions to copy the transcript so far. |
| Stop a response and dismiss widgets | Press **Esc** or use the stop control. |

<p align="center">
  <img src="docs/images/mitra-dictation.png" width="680" alt="Listening indicator at the notch and a movable transcript reading Explain Saturn in Hindi">
</p>

## Plan a trip by voice

With [direct Sarvam](#direct-sarvam-and-privacy), hold **Control + Option** for each request and release to hear the answer. You can also type each prompt with **Option + Space**.

1. “Plan two days in Mumbai. Show me the stops on a map.” Match the first stop on the day card to its numbered pin.
2. “Show me the weather in Mumbai this week.” Open **Precipitation** and compare two hours before picking a walking time.
3. “Translate ‘Where is the nearest station?’ into Hindi.” Listen, hide the translation, then reveal it to check the phrase.

## Try an offline lesson

**Which stage of the water cycle forms clouds?** [Try it in English](https://mitra-mac.vercel.app/?example=cycle#examples) or [open the Hindi lesson](https://mitra-mac.vercel.app/?example=cycle&lesson=hi#examples). The website and Mac app use the [same quiz](panel/src/waterCycle.ts). The first three steps below work on the Mac without an account.

1. Press **⌥ Space** and choose **Water cycle**. Select a stage or click its number on the diagram.
2. Click **Test yourself**. Try **Evaporation**, then **Condensation**. The first answer gives a hint and the second explains why clouds form. Choose **Next question** to continue the four-question quiz.
3. Open **More → Language and lessons → जल चक्र हिन्दी में** to hear and read the same lesson in Hindi. Offline speech uses a voice installed on your Mac.
4. With [direct Sarvam](#direct-sarvam-and-privacy) enabled, ask **“Translate Water vapour cools into Hindi.”** Choose **Hide translation**, say the phrase, then reveal it to check your recall.

| Explore a stage | Check your understanding in Hindi |
| :---: | :---: |
| ![Water cycle with four stages and a self-test](docs/images/water-cycle.png) | ![Hindi recall question and four interactive answers](docs/images/water-cycle-hi.png) |

## What Sarvam does

| When you… | What runs in a direct Sarvam session |
| --- | --- |
| Hold Control and Option to speak | [Saaras](helper/src/speech/sarvam.ts) transcribes the audio. |
| Ask “What language is this: तुम्ही कसे आहात?” | [Sarvam Language Identification](https://docs.sarvam.ai/api/api-guides-tutorials/text-processing/language-detection) checks the phrase. Mitra shows the language and script. Hide the answer to practise recognizing it. |
| Ask for a visual explanation | Explicit “Explain visually how…” prompts turn Sarvam’s steps into an interactive card. For other eligible prompts [Prism](helper/src/models/visualAnswer.ts) can recommend a process diagram, comparison or spatial view. A low-confidence or late decision leaves the usual assistant in control. |
| Explore a new topic | [Sarvam 105B Conversations](helper/src/models/sarvam.ts) writes the explanation and structured drawing instructions. Mitra renders the graphics on your Mac. |
| Ask to translate a short phrase | [Mayura](helper/src/models/visualAnswer.ts) translates the phrase. Mitra shows the original alongside it and speaks the result. If translation is unavailable, the regular chat model can answer. |
| Listen or interrupt | [Bulbul](helper/src/speech/sarvamVoice.ts) speaks the response. Hold the shortcut again to interrupt. |

[The turn handler](helper/src/turn.ts) selects between the model and specialized tools. The phrase translator recognizes requests targeting Bengali, Gujarati, Hindi, Kannada, Malayalam, Marathi, Odia, Punjabi, Tamil and Telugu, as well as English. This is the set of configured languages. Live speech quality has not been verified for every language.

Built-in diagrams and 3D lessons use authored scenes so they open without waiting for a chat completion. Sightseeing photos come from external sources. Mitra does not synthesize photorealistic images.

## Interactive cards

### Find a dry hour for a walk

Ask **“Show me the weather in Mumbai this week.”** Choose **Precipitation**, then drag across the chart to compare hours. Pick another day to see its forecast. Select that day again to return to current conditions. The header opens the source.

| Hourly rain chance in Mumbai | Temperature through the day in Kyoto |
| :---: | :---: |
| ![Mumbai sample with a 70% chance of rain at 10 am](docs/images/mumbai-forecast.png) | ![Kyoto sample showing 20°C at 11 am on the temperature curve](docs/images/forecast.png) |

These cards show sample data. Live forecasts use Open-Meteo and need an internet connection. Hourly detail depends on availability.

### Plan a trip or work through a question

Try these prompts in a direct Sarvam session.

- **“Plan two days in Mumbai. Show me the stops on a map.”** Match each stop to its map number. Zoom the map, drag to explore and use **Hide tips** for a compact itinerary. Select a linked stop to open directions. Photos appear when available.
- **“Explain visually how a rainbow forms.”** On a step-by-step card, select a heading to fold or reveal its explanation. Tab and Space work on the controls too.
- **“Compare ceramic and steel by durability.”** Mitra can put their properties side by side in a table and speak the main tradeoff.

| Explore a route | How a rainbow forms |
| :---: | :---: |
| ![Mumbai itinerary with photos and collapsible tips](docs/images/trip.png) | ![Example step-by-step card showing a light ray entering a raindrop](docs/images/rainbow.png) |

### Work with your own numbers

- Type `Chart sales: Jan 32, Feb 48, Mar 41, Apr 67` and choose **Highest first**. The speaker beside a row starts reading from that month.
- When facts share a unit, select a nonzero value to compare the others against it. In a table, use the small bar icon in a numeric header to switch the highlighted column.

| Sort monthly changes | Compare quantities |
| :---: | :---: |
| ![Monthly chart with positive and negative values, sorting and speech](docs/images/chart.png) | ![Choose a baseline to compare pages read](docs/images/comparison.png) |

### Practice a translation

Choose **More → Language and lessons → Translate a phrase…**, edit the example and press **Return**. The phrase card lets you hide the answer and check your pronunciation against the spoken translation.

<p align="center"><img src="docs/images/translation.png" width="460" alt="English and Hindi versions of a question about the nearest station, with a recall control"></p>

## Choose a voice

Open **Settings → Voice**. Search for a speaker or style. Click the play button to audition a sample, then select the name to use it. The hackathon demo uses Sarvam’s latest TTS model. The expressive option appears on separately enabled installations. The installer includes no provider credentials or private model configuration.

<p align="center"><img src="docs/images/mitra-voice.png" width="465" alt="Voice settings with a selected speaker, preview controls and a searchable list of styles"></p>

## Explore in 3D

Choose **More → 3D models → Earth and Moon**. Drag to rotate, scroll to zoom and choose **हिन्दी** to switch the explanation. Select a label to highlight it and use the arrow keys to move between parts. The six built-in 3D lessons cover Saturn, Earth and Moon, an electric motor, water, methane and carbon dioxide. They work offline with the voices installed on your Mac.

| Electric motor | Water in Hindi | Earth and Moon |
| :---: | :---: | :---: |
| [![Cutaway showing the motor shaft, winding, rotor and stator](docs/images/motor.png)](docs/images/motor.png) | [![Water molecule with oxygen and hydrogen labeled in Hindi](docs/images/water-hi.png)](docs/images/water-hi.png) | [![Earth and the Moon with a schematic orbital path](docs/images/orbit.png)](docs/images/orbit.png) |
| See how the rotor turns. | Inspect the bent molecule. | Follow the orbit. |

Double-click a handle to arrange related visuals, or use the split rectangle to snap one window. Toggle the label icon for an unobstructed model. Drag a visual by its handle. Resize it from the lower-right corner or use the diagonal arrows to fit it again. In a direct Sarvam session, select the pencil and circle a part. An orange outline confirms the selection. Ask **“Make this green.”** The assistant receives the selected part reference. Unmatched ink stays on the widget.

## Customize the dashboard

Open **Settings → Dashboard**. Drag the preview to move the open dashboard, or set its horizontal position and distance from the top. **Reset position** restores the fit reported by macOS. The opening area stays at the camera or the top edge of an external display.

Choose three shortcuts under **Quick access**. Picking a shortcut twice swaps its position. Tools you replace stay in **More**.

**More → Cowork** starts an editable request for a Mac action, reminder, trip, visual or explanation. Choose visible tasks in **Settings → Cowork**. Hiding a shortcut changes the menu only. Press Return to submit a request.

<p align="center">
  <img src="docs/images/mitra-dashboard.png" width="49%" alt="Drag the dashboard preview or change the three quick access buttons">
  <img src="docs/images/mitra-cowork.png" width="49%" alt="Choose which tasks appear in Cowork">
</p>

## Mac controls

Mac controls are experimental. Start with the default permission level and check the result after each step.

1. In **Settings → Permissions**, leave **Ask for approval** selected. Enable Accessibility for the copy of Mitra you are running and connect Sarvam under **Accounts**.
2. Choose **More → Cowork → Use my Mac** and complete the request, or say **“Use my Mac to open Clock and show the stopwatch.”**
3. Review what will be shared. After approval, [Sarvam proposes one action](app/Sources/MitraCore/MacPlan.swift) from the available controls. Mitra [rechecks the app and control](app/Sources/Mitra/Local/MacControls.swift) before acting. Watch the notch and press **Esc** or **Stop** to cancel future steps.

| Setting | What happens |
| --- | --- |
| Ask for approval | Check the request, then approve each step. This is the default. |
| Approve for me | Check the request once. Mitra can open the named apps and navigate recognized views. It asks before edits. |
| Full access | Explicit opt-in. Each task sends the request and controls to Sarvam immediately. Mitra can also type in supported empty fields and operate [recognized controls](app/Sources/MitraCore/MacApproval.swift) without another prompt. |

<p align="center"><img src="docs/images/mitra-permissions.png" width="610" alt="Permissions with three levels for Use my Mac and macOS access settings"></p>
<p align="center"><img src="docs/images/mitra-mac-step.png" width="420" alt="Step 2 asks to type Gateway of India, Mumbai into Maps search"></p>

Name the apps in your request. Supported system apps are Calculator, Calendar, Clock, Maps, Notes, Reminders and TextEdit. Each task is limited to eight actions. Available buttons vary by app, language and window. Unknown actions need review or are refused. Changing the permission level stops the task. These preferences stay on this Mac and do not authorize other tools, scripts or shell commands.

Sarvam receives the goal, supported app names, eligible control labels and completed steps, including text entered by Mitra. Labels can contain private data. The planner excludes screenshots, clipboard contents and existing text field values. macOS permissions and hidden apps still apply.

### Other Mac tools

- **Focus.** Ask “Focus for 25 minutes.” Click the countdown to pause, resume or end. It persists across launches and defers Mitra job notices. System notifications are unchanged.
- **Coding apps.** Enable **Settings → General → Show running coding apps** to switch to recognized editors from the notch. The icons indicate running apps. Only Mitra jobs report progress or questions.
- **Calendar and Reminders.** Ask “Schedule a design review tomorrow at 3 pm and remind me 15 minutes before.” Review both together. **Undo** removes the items created by that action.
- **Mail.** Ask for an email draft. Review the recipient and text before opening the draft in Mail. Sending remains manual.
- **Document AI.** Choose **More → Read a document**, select a language and a PDF of up to 20 pages, PNG or JPEG up to 10 MB. **Send to Sarvam** uploads that file. Stopping ends local polling, while the [remote job](app/Sources/MitraCore/DocumentParse.swift) may continue.
- **Token Factory.** Select **Gemma 4 31B** under **Settings → General → Model** for text and tools with Sarvam. The Mac task planner uses this choice or defaults to Sarvam 105B Conversations.

## Dictate into another app

Connect a direct Sarvam account in **Settings → Accounts** and enable **Dictate into other apps** under **Voice**.

1. Click a text field and hold **Shift + Option + Space** while speaking. Keep each draft under 29 seconds. Press **Esc** or click **Cancel** to discard the recording.
2. Release the keys to send the recording to [Sarvam Dictate](https://docs.sarvam.ai/api-reference/dictate/clip). Mitra chooses a formatting rule for email, chat, notes or plain text. The request contains audio and formatting instructions. It excludes the app name, screenshots, clipboard and document text.
3. Review the draft at the notch. Choose **Insert**, **Copy** or **Discard**. Insertion requires Accessibility access and the original field to remain focused. Terminals and unsupported fields offer Copy. Mitra never presses Return.

<p align="center">
  <img src="docs/images/mitra-draft.png" width="490" alt="Reviewing a dictated message before inserting it in Notes">
</p>

## Card controls

Choose a toolbar layout in **Settings → Cards**. Move the pointer to the right edge of a card to show its tools. Choose **Top** or **Compact** to show them at the top instead. Switch off **Automatically hide the toolbar** to keep the tools visible. Select the pencil with a stroke to annotate a part, then the eraser to clear it.

<p align="center">
  <img src="docs/images/mitra-cards.png" width="540" alt="Card settings showing Top, Compact and Side positions with automatic hiding enabled">
</p>

Try these questions in a direct Sarvam session. Mitra calculates the values locally and shows the card before the spoken answer.

- **“Compare times in Mumbai, London and New York.”** Move the slider in 15-minute steps to plan a call. Choose **Now** to return to local time.
- **“Convert 32 degrees Celsius to Fahrenheit.”** Edit the number, change units or swap them. The converter supports 23 units across temperature, distance, mass and volume.

## Things to try

| Ask Mitra | What happens | Requires |
| --- | --- | --- |
| “Open Calculator” or “Safari kholo” | Opens an installed app. | Local commands |
| `Chart sales: Jan 32, Feb 48, Mar 41, Apr 67` | Plots your values in a floating chart. | Local commands |
| “Explain my screen” | Summarizes recognized screen text on the Mac. | Screen access and Apple Intelligence |
| “Explain rainbows in Tamil” | Answers in the requested language. | Approved hosted access or a personal Sarvam key |
| “Draw a 3D water molecule” then “Make the oxygen blue” | Updates the selected atom during the conversation. | Personal Sarvam key for edits |
| “Plan four days in Tokyo with a map and photos” | Builds day cards, pins matched stops and adds available photos. | Direct online tools |

## Work with files and text on your Mac

Press **⌥ Space** to open the launcher. These tools run locally without a Sarvam account.

<p>
  <img src="docs/images/folder-scan.png" width="49%" alt="Folder report with a proportional storage bar, file counts and sizes by category">
  <img src="docs/images/capture-text.png" width="49%" alt="Text captured from a selection, with Find, Read aloud, Copy all and Explain on Mac">
</p>

| Choose in the launcher | What to try |
| --- | --- |
| **Scan folder** or **More → Files and screen → Scan Downloads** | See how much space each file type uses. Pick a type, sort by name or size, then click a file to reveal it in Finder. ⌘R rescans. Only visible top-level files count. Mitra skips hidden files, subfolders, aliases and symbolic links. |
| **Capture text** | Drag over text or press **Esc** to cancel. Search with ⌘F, select a passage, copy everything or listen. The image is processed in memory on your Mac. Screen exclusions apply. |
| **Read clipboard** | Hear copied text aloud and choose Stop to end playback. Refresh after copying something else. Mitra skips clipboard content marked as concealed. |
| **More → Files and screen → Read text in copied image** | Copy a screenshot, then extract and search the words in it without sharing your display. |

Choose **Done** or close the launcher to clear the result. Reopening the launcher starts with a fresh view. The tools keep file lists, images and recognized text out of chat. A spoken request can use your configured transcription provider. **Explain on Mac** uses Apple Intelligence for the first 3,600 characters of a selection or clipboard result.

With Apple Intelligence available, general questions can use Apple’s on-device model. **Follow up** uses excerpts from up to two previous local exchanges. **New chat** clears that context.

## Mitra Cloud

<p align="center">
  <img src="docs/images/mitra-cloud.png" width="46%" alt="Mitra Cloud settings with sign-in, account creation and a shared examples library">
</p>

Open **Settings → Cloud**. You can use Mitra without signing in. The current email sender only delivers to project team members. [See the email setup guide](docs/cloud.md#email-confirmation).

If the confirmation link opened localhost, try signing in. If your email is still unconfirmed, enter it and select **Resend confirmation email**. Open only the newest link.

- **Shared library.** Select **Load shared examples** to fetch published prompts through Render. Select one to edit it in the launcher. Press **Return** or click the send arrow when ready. The examples also appear under **More** for the rest of the session.
- **Private settings.** Create an account, confirm your email and sign in. **Save to cloud** stores your model and voice choices in Supabase. **Restore on this Mac** applies those choices on another Mac. Sign-in lasts for the current app session.
- **Hosted Sarvam.** Approved accounts can enable **Use hosted Sarvam for questions** without supplying a personal provider key. The gateway sends only the current text question to Sarvam 105B Conversations. Each question stands alone. The default allowance is 10 requests per UTC day. Approval is manual.

The gateway runs on Render’s free tier and may take time to wake up. Supabase stores published examples, account information, the two preferences and a daily usage counter for approved accounts. The gateway does not save question text or answers. [Cloud setup and access controls](docs/cloud.md).

## Direct Sarvam and privacy

For live Sarvam transcription, speech and conversational visual edits, select Sarvam under **Settings → General → Model** and add your own key under **Settings → Accounts**. Direct voice sessions can send audio, questions, relevant tool results and reply text to Sarvam. Usage may incur charges. The installer contains no Sarvam key.

**Settings → Memory → Learn from conversations** is on by default. When configured, Sarvam 105B can review conversation content for details to remember even if another model answers. Memory files are plain text on this Mac. Turning learning off leaves existing notes in place.

For local dictation, grant Microphone and Speech Recognition. Accessibility enables broader keyboard handling. Without it, global Escape may be unavailable. Right-click the launcher microphone for a spoken test. For **Capture text** and full-display reading, allow Screen Recording. For a single window, choose **More → Files and screen → Explain a window…** when macOS offers a picker. Review excluded apps in **Settings → Screen**. Mitra keeps screen summaries on the Mac. A spoken command can still go through the configured transcription provider.

If macOS shows Mitra enabled but Capture Text fails, choose **Settings → Screen → Check Access**. This asks macOS for a list of displays without taking a screenshot. If macOS declines, use **Show this copy of Mitra in Finder** to identify the running app. Remove the old Mitra entry from Screen & System Audio Recording and add this copy, then reopen it. You can also press **⇧⌃⌘4**, drag over text and choose **Read copied image**.

## Demo video

[![Watch the Mitra demo showing a Mumbai itinerary with a map and two day cards](site/poster.jpg)](https://mitra-mac.vercel.app/#demo)

[Watch the 70-second walkthrough](https://mitra-mac.vercel.app/#demo) or [download the video](https://mitra-mac.vercel.app/mitra.mp4)

Plan two days in Mumbai, explore the forecast, change the oxygen atom in a water molecule and hear a Moon orbit lesson in Hindi. The edited demo combines a Higgsfield opening, questions voiced with Sound, Mitra’s Sarvam replies and staged desktop examples. It shows the card toolbar with sample weather. The timing reflects the edit.

## Development

Use Xcode with Swift 6.2 or later, Node 24 and npm on macOS 26 or later. The active Swift target is in [app](app/), the assistant runs in [helper](helper/), and [panel](panel/) renders the visuals.

From the repository root, build and launch the development app. Quit any installed copy first so only one app handles the keyboard shortcuts.

```sh
./script/build_and_run.sh --verify
```

The script creates `build/Mitra.app`, launches it and checks that the helper starts. Open **⌥ Space** and try **Water cycle** without setting up a provider.

### Run the tests

```sh
swift test --package-path app
(cd helper && npm ci && npm run typecheck && npm test)
(cd panel && npm ci && npm run typecheck && npm test)
node --test cloud/server.test.mjs script/confirmation.test.mjs
node script/sync-clock.mjs --check
node panel/sync-lesson.mjs --check
```

The development bundle uses your installed Node path and can reference an ignored local `.env` containing `SARVAM_API_KEY`. Rebuild after moving the checkout or Node. The release script excludes that development configuration. Provider tests use simulated responses and local loopback servers. The native OCR tests use Apple Vision on generated images. These checks do not exercise a physical microphone or a live provider account.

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
