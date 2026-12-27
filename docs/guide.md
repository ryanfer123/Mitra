# Using Mitra

[Install](#try-mitra) &nbsp; [Offline lesson](#try-an-offline-lesson) &nbsp; [Cards](#interactive-cards) &nbsp; [3D models](#explore-in-3d) &nbsp; [Files and text](#work-with-files-and-text-on-your-mac) &nbsp; [Video](#demo-video)

## Try Mitra

<img align="right" src="images/icon.png" width="78" alt="Mitra app icon">

**In a browser** you can [play a bilingual example and copy the Hindi directions](https://mitra-mac.vercel.app/#languages), [compare three cities](https://mitra-mac.vercel.app/#practice-slot) or [explore a sample forecast](https://mitra-mac.vercel.app/#examples). These examples use recordings and local browser controls. The full voice assistant runs on a Mac.

**Install on Apple silicon with macOS 26 or later**

1. [Download the latest DMG](https://github.com/ryanfer123/Mitra/releases/latest), drag Mitra into Applications and open it. The installer includes Node.
2. Practice **Option + Space**, then hold **Control + Option** and release. Practice leaves the microphone off. Choose an offline lesson in English or Hindi, type a question, scan a folder or capture text. To repeat the tour, open **Settings → Practice shortcuts**.
3. For online questions, voice conversations and draft revisions, [connect Sarvam](sarvam.md#direct-sarvam-and-privacy). [Mitra Cloud](sarvam.md#mitra-cloud) also offers text answers for approved accounts.

<p align="center">
  <img src="images/mitra-welcome.png" width="47%" alt="Practice pressing Option and Space on the first launch">
  <img src="images/mitra-tasks.png" width="47%" alt="Choose a lesson, question, folder or screen capture after practicing">
</p>

The release includes a SHA-256 digest for verifying the download. The installer is ad hoc signed and lacks Apple notarization. If macOS blocks it, see [Apple’s guidance on downloaded apps](https://support.apple.com/en-us/102445).

| To do this | Use |
| --- | --- |
| Ask from another app | Press **⌥ Space**, type a question and press **Return**. |
| Ask by voice | Hold **⌃ Control + ⌥ Option**, speak and release. Hold again to interrupt. |
| Edit a transcript before sending | Click the microphone in the launcher, dictate, then review the text before pressing **Return**. |
| Move or copy a caption | Drag the text, copy the current sentence or expand the captions to copy the transcript so far. |
| Stop a response and dismiss widgets | Press **Esc** or use the stop control. |

<p align="center">
  <img src="images/mitra-dictation.png" width="680" alt="Listening indicator at the notch and a movable transcript reading Explain Saturn in Hindi">
</p>

## Plan a trip by voice

With [direct Sarvam](sarvam.md#direct-sarvam-and-privacy), hold **Control + Option** for each request and release to hear the answer. You can also type each prompt with **Option + Space**.

1. “Plan two days in Mumbai. Show me the stops on a map.” Match the first stop on the day card to its numbered pin.
2. “Show me the weather in Mumbai this week.” Open **Precipitation** and compare two hours before picking a walking time.
3. “Translate ‘Where is the nearest station?’ into Hindi.” Listen, hide the translation, then reveal it to check the phrase.

## Try an offline lesson

**Which stage of the water cycle forms clouds?** [Try it in English](https://mitra-mac.vercel.app/?example=cycle#examples) or [open the Hindi lesson](https://mitra-mac.vercel.app/?example=cycle&lesson=hi#examples). The website and Mac app use the [same quiz](../panel/src/waterCycle.ts). The first three steps below work on the Mac without an account.

1. Press **⌥ Space** and ask “Show the water cycle”. Select a stage or click its number on the diagram.
2. Click **Test yourself**. Try **Evaporation**, then **Condensation**. The first answer gives a hint and the second explains why clouds form. Choose **Next question** to continue the four-question quiz.
3. Ask “Show the water cycle in Hindi” to hear and read the same lesson in Hindi. Offline speech uses a voice installed on your Mac.
4. With [direct Sarvam](sarvam.md#direct-sarvam-and-privacy) enabled, ask **“Translate Water vapour cools into Hindi.”** Choose **Hide translation**, say the phrase, then reveal it to check your recall.

| Explore a stage | Check your understanding in Hindi |
| :---: | :---: |
| ![Water cycle with four stages and a self-test](images/water-cycle.png) | ![Hindi recall question and four interactive answers](images/water-cycle-hi.png) |

## Interactive cards

### Find a dry hour for a walk

Ask **“Show me the weather in Mumbai this week.”** Choose **Precipitation**, then drag across the chart to compare hours. Pick another day to see its forecast. Select that day again to return to current conditions. The header opens the source.

| Hourly rain chance in Mumbai | Temperature through the day in Kyoto |
| :---: | :---: |
| ![Mumbai sample with a 70% chance of rain at 10 am](images/mumbai-forecast.png) | ![Kyoto sample showing 20°C at 11 am on the temperature curve](images/forecast.png) |

These cards show sample data. Live forecasts use Open-Meteo and need an internet connection. Hourly detail depends on availability.

### Plan a trip or work through a question

Try these prompts in a direct Sarvam session.

- **“Plan two days in Mumbai. Show me the stops on a map.”** Match each stop to its map number. Zoom the map, drag to explore and use **Hide tips** for a compact itinerary. Select a linked stop to open directions. Photos appear when available.
- **“Explain visually how a rainbow forms.”** On a step-by-step card, select a heading to fold or reveal its explanation. Tab and Space work on the controls too.
- **“Compare ceramic and steel by durability.”** Mitra can put their properties side by side in a table and speak the main tradeoff.

| Explore a route | How a rainbow forms |
| :---: | :---: |
| ![Mumbai itinerary with photos and collapsible tips](images/trip.png) | ![Example step-by-step card showing a light ray entering a raindrop](images/rainbow.png) |

### Work with your own numbers

- Type `Chart sales: Jan 32, Feb 48, Mar 41, Apr 67` and choose **Highest first**. The speaker beside a row starts reading from that month.
- When facts share a unit, select a nonzero value to compare the others against it. In a table, use the small bar icon in a numeric header to switch the highlighted column.

| Sort monthly changes | Compare quantities |
| :---: | :---: |
| ![Monthly chart with positive and negative values, sorting and speech](images/chart.png) | ![Choose a baseline to compare pages read](images/comparison.png) |

### Practice a translation

Type “Translate Where is the nearest metro station? into Hindi” and press **Return**. The phrase card lets you hide the answer and check your pronunciation against the spoken translation.

<p align="center"><img src="images/translation.png" width="460" alt="English and Hindi versions of a question about the nearest station, with a recall control"></p>

## Explore in 3D

Ask “Show the Moon orbiting Earth in 3D”. Drag to rotate, scroll to zoom and choose **हिन्दी** to switch the explanation. Select a label to highlight it and use the arrow keys to move between parts. The six built-in 3D lessons cover Saturn, Earth and Moon, an electric motor, water, methane and carbon dioxide. They work offline with the voices installed on your Mac.

| Electric motor | Water in Hindi | Earth and Moon |
| :---: | :---: | :---: |
| [![Cutaway showing the motor shaft, winding, rotor and stator](images/motor.png)](images/motor.png) | [![Water molecule with oxygen and hydrogen labeled in Hindi](images/water-hi.png)](images/water-hi.png) | [![Earth and the Moon with a schematic orbital path](images/orbit.png)](images/orbit.png) |
| See how the rotor turns. | Inspect the bent molecule. | Follow the orbit. |

Double-click a handle to arrange related visuals, or use the split rectangle to snap one window. Toggle the label icon for an unobstructed model. Drag a visual by its handle. Resize it from the lower-right corner or use the diagonal arrows to fit it again. In a direct Sarvam session, select the pencil and circle a part. An orange outline confirms the selection. Ask **“Make this green.”** The assistant receives the selected part reference. Unmatched ink stays on the widget.

## Card controls

Choose a toolbar layout in **Settings → Cards**. Move the pointer to the right edge of a card to show its tools. Choose **Top** or **Compact** to show them at the top instead. Switch off **Automatically hide the toolbar** to keep the tools visible. Select the pencil with a stroke to annotate a part, then the eraser to clear it.

<p align="center">
  <img src="images/mitra-cards.png" width="540" alt="Card settings showing Top, Compact and Side positions with automatic hiding enabled">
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
  <img src="images/folder-scan.png" width="49%" alt="Folder report with a proportional storage bar, file counts and sizes by category">
  <img src="images/capture-text.png" width="49%" alt="Text captured from a selection, with Find, Read aloud, Copy all and Explain on Mac">
</p>

| Choose in the launcher | What to try |
| --- | --- |
| **Scan folder** or “Scan Downloads” | See how much space each file type uses. Pick a type, sort by name or size, then click a file to reveal it in Finder. ⌘R rescans. Only visible top-level files count. Mitra skips hidden files, subfolders, aliases and symbolic links. |
| **Capture text** | Drag over text or press **Esc** to cancel. Search with ⌘F, select a passage, copy everything or listen. The image is processed in memory on your Mac. Screen exclusions apply. |
| **Read clipboard** | Hear copied text aloud and choose Stop to end playback. Refresh after copying something else. Mitra skips clipboard content marked as concealed. |
| “Read copied image” | Copy a screenshot, then extract and search the words in it without sharing your display. |

Choose **Done** or close the launcher to clear the result. Reopening the launcher starts with a fresh view. The tools keep file lists, images and recognized text out of chat. A spoken request can use your configured transcription provider. **Explain on Mac** uses Apple Intelligence for the first 3,600 characters of a selection or clipboard result.

With Apple Intelligence available, general questions can use Apple’s on-device model. **Follow up** uses excerpts from up to two previous local exchanges. **New chat** clears that context.

## Demo video

[![Watch the Mitra demo showing a Mumbai itinerary with a map and two day cards](../site/poster.jpg)](https://mitra-mac.vercel.app/#demo)

[Watch the 70-second walkthrough](https://mitra-mac.vercel.app/#demo) or [download the video](https://mitra-mac.vercel.app/mitra.mp4)

Plan two days in Mumbai, explore the forecast, change the oxygen atom in a water molecule and hear a Moon orbit lesson in Hindi. The edited demo combines a Higgsfield opening, questions voiced with Sound, Mitra’s Sarvam replies and staged desktop examples. It shows the card toolbar with sample weather. The timing reflects the edit.

[Back to Mitra](../README.md) &nbsp; [Cowork](cowork.md) &nbsp; [Sarvam and privacy](sarvam.md) &nbsp; [Development](development.md)
