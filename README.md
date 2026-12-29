[![Mitra — Talk to your Mac. Built with Sarvam AI. A Mumbai train passes the Gateway of India beneath a question in English and Hindi.](docs/images/mitra-mumbai.jpg)](https://mitra-mac.vercel.app/)

<p align="center">
  <a href="https://mitra-mac.vercel.app/journey.mp4"><b>Watch the film · 2:04</b></a> &nbsp; · &nbsp;
  <a href="https://mitra-mac.vercel.app/#examples"><b>Try 12 examples</b></a> &nbsp; · &nbsp;
  <a href="https://github.com/ryanfer123/Mitra/releases/download/v0.6.6/Mitra-0.6.6-macOS-arm64.dmg"><b>Download Mitra 0.6.6</b></a>
</p>

# Mitra for Mac

Ask Mitra to plan a weekend in Mumbai, say “Where is the nearest station?” in Hindi or search two apps side by side. Speak or type from the notch on your Mac. Mitra can answer aloud, draw a diagram or show you a plan to approve.

[Hear the Hindi translation](https://mitra-mac.vercel.app/#languages) · [Watch the 32-second cut](https://mitra-mac.vercel.app/mumbai.mp4) · [See the Mac walkthrough](https://mitra-mac.vercel.app/#demo)

## What Sarvam does

| Try a request | What happens |
| --- | --- |
| [Translate a question](https://mitra-mac.vercel.app/?route=phrase#how) | **Saaras** transcribes your voice, **Mayura** translates the phrase and **Bulbul** reads it aloud. |
| [Identify a language](https://mitra-mac.vercel.app/?route=language#how) | **Language Identification** recognises “तुम्ही कसे आहात?” as Marathi written in Devanagari. |
| [Explain a rainbow](https://mitra-mac.vercel.app/?route=rainbow#how) | **Prism** can suggest a diagram. **Sarvam 105B** explains the steps and supplies drawing instructions. Your Mac draws the result. |
| [Search two apps](https://mitra-mac.vercel.app/?route=cowork#how) | **Sarvam 105B** checks the plan against your request. You review the actions before Cowork types on your Mac. |

## Sarvam integrations

[![Four stops on the Mumbai line. Managed Agents, Voice Agents, Content Studio and Indus Cowork.](docs/images/sarvam-line.jpg)](https://mitra-mac.vercel.app/#integrations)

Open **Settings → Integrations** after connecting your Sarvam account. Choose a tool below to jump to its scene on the website. The browser demos use recordings and sample data. Live tools depend on your Sarvam account and workspace and may incur charges.

- [**Managed Agents · 1:20**](https://mitra-mac.vercel.app/?service=search#integrations) — Check museum hours with a search-only agent and follow the links to the sources.
- [**Voice Agents · 1:28**](https://mitra-mac.vercel.app/?service=voice#integrations) — Talk to an agent you’ve deployed in your workspace for up to 90 seconds on your Mac.
- [**Content Studio · 1:35**](https://mitra-mac.vercel.app/?service=studio#integrations) — Transcribe a recording with Saaras, make a voiceover with Bulbul or dub a travel diary into Hindi.
- [**Indus Cowork · 1:47**](https://mitra-mac.vercel.app/?service=indus#integrations) — Refine a trip brief with Sarvam 105B, then paste and submit it yourself in the Indus web workspace.

## Try Mitra

<p align="center"><img src="docs/images/mitra-home.png" width="680" alt="The Mitra notch with a question field, microphone, folder scan, text capture, clipboard and Cowork"></p>

1. On **Apple silicon with macOS 26 or later**, drag Mitra into Applications and open it. The app is ad hoc signed and lacks Apple notarization. [SHA-256 checksum](https://github.com/ryanfer123/Mitra/releases/download/v0.6.6/Mitra-0.6.6-macOS-arm64.dmg.sha256). [Check Apple’s guidance](https://support.apple.com/en-us/102445) if macOS blocks it.
2. Connect your Sarvam key under **Settings → Accounts**. Press **Option + Space** and type “Show the water cycle in Hindi.” Choose **Test yourself** to try the quiz.
3. To ask by voice, hold **Control + Option**, speak and release. Hold again to interrupt.

[Release notes](docs/releases/0.6.6.md) &nbsp; [Choose a voice](docs/sarvam.md#choose-a-voice) &nbsp; [Explore the illustrated guide](docs/guide.md)

## Mac controls

Enable Accessibility for the installed copy of Mitra. If it stops working after an update, turn Mitra off and on again in **System Settings → Privacy & Security → Accessibility**. For the best results, also turn on **Recognize text and icons** in Settings → Cowork and allow Screen Recording, so Cowork can find buttons without labels.

With Brave installed, try this in Cowork.

> Open Brave and search for monsoon in Mumbai, then open Dictionary and search for monsoon, then put them side by side.

Review the steps in the notch. Sarvam checks the plan. Mitra searches with Brave’s default engine and fills Dictionary’s search field. Say “Search the web for monsoon in Mumbai” to use your default browser. **Stop** cancels the remaining steps. Controls vary by app. [Check supported actions and approval settings](docs/cowork.md).

## Accounts and privacy

Add your own key under **Settings → Accounts** and select Sarvam under **General → Model**. Direct sessions can send audio, questions and tool results to Sarvam and may incur charges. Memory learning is on by default. [Review data sharing](docs/sarvam.md#direct-sarvam-and-privacy).

### Mitra Cloud

[Cloud access](docs/sarvam.md#mitra-cloud) is optional. The shared examples and preference sync are separate from Sarvam authentication. [Read the Sarvam integration guide](docs/sarvam.md#integrations).

## Development

Use Xcode with Swift 6.2 or later, Node 24 and npm. Quit any running copy, then run `./script/build_and_run.sh --verify` from the repository root. [Build, test and package Mitra](docs/development.md).

Built for the Open Initiative track of the Sarvam Year-End Hackathon. [MIT license](LICENSE)
