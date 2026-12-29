[![Mitra — Talk to your Mac. Built with Sarvam AI. A Mumbai train passes the Gateway of India beneath a question in English and Hindi.](docs/images/mitra-mumbai.jpg)](https://mitra-mac.vercel.app/)

<p align="center">
  <a href="https://mitra-mac.vercel.app/journey.mp4"><b>Watch the film · 2:04</b></a> &nbsp; · &nbsp;
  <a href="https://mitra-mac.vercel.app/#examples"><b>Try 12 examples</b></a> &nbsp; · &nbsp;
  <a href="https://github.com/ryanfer123/Mitra/releases/download/v0.6.6/Mitra-0.6.6-macOS-arm64.dmg"><b>Download Mitra 0.6.6</b></a>
</p>

# Mitra for Mac

**Mitra is a voice assistant that lives in your Mac’s notch, built on Sarvam AI.** Ask in English, Hindi or another Indian language. Mitra answers aloud and draws what it’s explaining. It can also work in your other Mac apps, and by default it shows you the steps before it starts.

<table>
  <tr>
    <td width="33%"><img src="docs/images/trip.png" alt="A Mumbai day plan with photos of the Gateway of India and Marine Drive"></td>
    <td width="33%"><img src="docs/images/translation.png" alt="Where is the nearest station? translated into Hindi"></td>
    <td width="33%"><img src="docs/images/motor.png" alt="A 3D cutaway of an electric motor with labelled parts"></td>
  </tr>
  <tr>
    <td align="center">“Plan a weekend in Mumbai”</td>
    <td align="center">“Translate ‘Where is the nearest station?’ into Hindi”<br><a href="https://mitra-mac.vercel.app/#languages">Hear it</a></td>
    <td align="center">“Show me an electric motor in 3D”</td>
  </tr>
</table>

**No Mac or Sarvam key?** The [website examples](https://mitra-mac.vercel.app/#examples) run in your browser with recordings and sample data.

## The problem

Many people in India think in one language and use their computer in another. Every question takes a detour through English, and a child who wonders why it rains can get stuck on the words before reaching the answer.

| | |
| --- | --- |
| **The usual way** | Think in Hindi → Type in English → Read in English → Translate it back |
| **With Mitra** | Ask “बारिश क्यों होती है?” (“Why does it rain?”) → See and hear the answer in Hindi |

Mitra is for anyone who would rather ask in Hindi or another Indian language. It can draw the answer and read it aloud.

## Get started

You need a Mac with Apple silicon, macOS 26 or later and your own Sarvam API key. Sarvam usage may incur charges.

1. **Install.** [Download the DMG](https://github.com/ryanfer123/Mitra/releases/download/v0.6.6/Mitra-0.6.6-macOS-arm64.dmg), drag Mitra into Applications and open it. Mitra isn’t notarized by Apple, so macOS may block it the first time. [Apple explains how to open it](https://support.apple.com/en-us/102445).
2. **Connect Sarvam.** Add your key under **Settings → Accounts**.
3. **Ask something.** Press **Option + Space** and type “Show the water cycle in Hindi.” Choose **Test yourself** to try the quiz.
4. **Use your voice.** Hold **Control + Option**, speak and release. Hold again to interrupt.

<p align="center"><img src="docs/images/mitra-home.png" width="680" alt="The Mitra notch with a question field, microphone, folder scan, text capture, clipboard and Cowork"></p>

[Illustrated guide](docs/guide.md) &nbsp;·&nbsp; [Choose a voice](docs/sarvam.md#choose-a-voice) &nbsp;·&nbsp; [Release notes](docs/releases/0.6.6.md) &nbsp;·&nbsp; [SHA-256 checksum](https://github.com/ryanfer123/Mitra/releases/download/v0.6.6/Mitra-0.6.6-macOS-arm64.dmg.sha256)

## How Mitra uses Sarvam

Mitra uses Sarvam from the moment you speak to the moment you hear a reply.

| Sarvam product | How Mitra uses it | Try it |
| --- | --- | --- |
| **Saaras** | Transcribes your voice as you hold the keys, and recordings in Content Studio | [Speak a request](https://mitra-mac.vercel.app/?route=phrase#how) |
| **Sarvam 105B** | Writes answers and drawing instructions, and checks Cowork’s plans | [Search two apps](https://mitra-mac.vercel.app/?route=cowork#how) |
| **Token Factory** | Serves the chat models, with Gemma 4 31B as an optional choice | **Settings → General → Model** |
| **Sarvam Prism** | Can suggest when a diagram would help | [Explain a rainbow](https://mitra-mac.vercel.app/?route=rainbow#how) |
| **Mayura** | Translates short phrases between English and ten Indian languages | [Translate a question](https://mitra-mac.vercel.app/?route=phrase#how) |
| **Language Identification** | Recognizes “तुम्ही कसे आहात?” as Marathi in Devanagari | [Identify a language](https://mitra-mac.vercel.app/?route=language#how) |
| **Bulbul** | Reads answers aloud and creates voiceovers | [Hear a Hindi translation](https://mitra-mac.vercel.app/#languages) |
| **Dictate** | Turns speech into a draft you review before inserting it in another app | [Set up dictation](docs/sarvam.md#dictate-into-another-app) |
| **Document AI** | Extracts text from PDFs and images in English and 22 Indian languages | Ask “Read a document” |

### Sarvam integrations

[![Four stops on the Mumbai line. Managed Agents, Voice Agents, Content Studio and Indus Cowork.](docs/images/sarvam-line.jpg)](https://mitra-mac.vercel.app/#integrations)

Mitra also connects to four Sarvam workspace tools. Find them under **Settings → Integrations**. What you can use depends on your Sarvam account and workspace. Each link opens a browser demo, and the time shows where it appears in the film.

- [**Managed Agents · 1:20**](https://mitra-mac.vercel.app/?service=search#integrations) — Check museum hours with a search-only agent and follow the links to the sources.
- [**Voice Agents · 1:28**](https://mitra-mac.vercel.app/?service=voice#integrations) — Talk for up to 90 seconds to an agent you’ve deployed in your workspace.
- [**Content Studio · 1:35**](https://mitra-mac.vercel.app/?service=studio#integrations) — Transcribe a recording, make a voiceover or dub a travel diary into Hindi.
- [**Indus Cowork · 1:47**](https://mitra-mac.vercel.app/?service=indus#integrations) — Refine a trip brief with Sarvam 105B, then paste and submit it yourself in the Indus web workspace.

[More about each integration](docs/sarvam.md#integrations)

## Cowork: let Mitra use your apps

With Brave installed, try this:

> Open Brave and search for monsoon in Mumbai, then open Dictionary and search for monsoon, then put them side by side.

1. Mitra shows the steps in the notch and waits for your approval.
2. Sarvam 105B checks the plan against your request.
3. Mitra opens the apps, types the searches and arranges the windows. **Stop** cancels the remaining steps.

Cowork is experimental, and results vary by app. It uses two macOS permissions:

- **Accessibility** is required. If Cowork stops working after an update, turn Mitra off and on again in **System Settings → Privacy & Security → Accessibility**.
- **Screen Recording** is recommended. With **Recognize text and icons** on in **Settings → Cowork**, Mitra can find buttons that have no label.

[Supported actions and approval settings](docs/cowork.md)

## How it works

```mermaid
flowchart LR
  You(["Your voice or text"]) --> App["Mac app<br/>Swift"]
  App <--> Helper["Assistant helper<br/>Node and TypeScript"]
  Helper <--> Sarvam["Sarvam AI"]
  App --> Panel["Visual cards<br/>TypeScript and Three.js"]
  App <-->|"plan checks"| Sarvam
  App -->|"approved steps"| Apps["Your Mac apps"]
```

- **Your Mac draws the visuals.** Sarvam sends drawing instructions, and Mitra turns them into cards, charts and 3D models you can explore.
- **Speech overlaps with thinking.** Your voice streams to Saaras as you talk, and drawing can start before the spoken answer. In a [small benchmark](benchmarks/README.md#packaged-helper-and-desktop-checks) of six synthetic voice prompts on an earlier build, audio was ready to play in a median of 0.71 seconds. That excludes microphone and speaker delay.
- **Cowork stays within limits.** It uses macOS Accessibility and stops if the app or search field changes unexpectedly.

## Privacy

- **On your Mac.** Your keys are stored in the macOS Keychain. Text recognition, calculations and graphics run locally.
- **Sent to Sarvam.** Audio, questions, approved text, tool results and replies can be sent to answer you.
- **Other services.** Weather comes from Open-Meteo, and sightseeing photos come from sources such as Wikipedia.
- **Memory.** Learning from conversations is on by default. Turn it off under **Settings → Memory**.
- **Mitra Cloud.** This optional account syncs your model and voice choices. It’s separate from your Sarvam key.

[Read the full privacy details](docs/sarvam.md#direct-sarvam-and-privacy)

## Development

You need Xcode with Swift 6.2 or later, Node 24 and npm. Quit any running copy of Mitra, then build and launch it:

```sh
git clone https://github.com/ryanfer123/Mitra.git
cd Mitra
./script/build_and_run.sh --verify
```

| Folder | Contents |
| --- | --- |
| [`app`](app/) | Mac app, Cowork and settings |
| [`helper`](helper/) | Conversations, speech and tools |
| [`panel`](panel/) | Cards, charts and 3D models |
| [`cloud`](cloud/) | Optional Mitra Cloud server |
| [`site`](site/) | Website and browser examples |

[Test and package Mitra](docs/development.md)

---

Built for the Open Initiative track of the Sarvam Year-End Hackathon.

Mitra builds on [Fiever](https://github.com/jaibhasin/fiever) by Jai Bhasin, used under the [MIT license](LICENSE).
