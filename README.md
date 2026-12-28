# Mitra

Ask a question by voice or text on your Mac. Mitra can show a map, explain a 3D model or work across apps from the notch.

[**Download Mitra 0.6.5**](https://github.com/ryanfer123/Mitra/releases/download/v0.6.5/Mitra-0.6.5-macOS-arm64.dmg) &nbsp; [Watch the 2-minute film](https://mitra-mac.vercel.app/journey.mp4) &nbsp; [32-second cut](https://mitra-mac.vercel.app/mumbai.mp4) &nbsp; [Try it in your browser](https://mitra-mac.vercel.app/?example=cowork#examples) &nbsp; [Release notes](docs/releases/0.6.5.md)

<img src="docs/images/mitra-home.png" width="680" alt="Mitra with a question field, microphone, folder scan, text capture, clipboard and Cowork">

## Try Mitra

1. On **Apple silicon with macOS 26 or later**, drag Mitra into Applications and open it. The app is ad hoc signed and lacks Apple notarization. [SHA-256 checksum](https://github.com/ryanfer123/Mitra/releases/download/v0.6.5/Mitra-0.6.5-macOS-arm64.dmg.sha256). [Check Apple’s guidance](https://support.apple.com/en-us/102445) if macOS blocks it.
2. Connect your Sarvam key under **Settings → Accounts**. Press **Option + Space** and type “Show the water cycle in Hindi.” Choose **Test yourself** to try the quiz.
3. To ask by voice, hold **Control + Option**, speak and release. Hold again to interrupt.

[Choose a voice](docs/sarvam.md#choose-a-voice) &nbsp; [Explore the illustrated guide](docs/guide.md)

## Mac controls

Enable Accessibility for the installed copy of Mitra. With Brave installed, try this in Cowork.

> Open Brave and search for monsoon in Mumbai, then open Dictionary and search for monsoon, then put them side by side.

Review the steps in the notch. Sarvam checks the plan. Mitra searches with Brave’s default engine and fills Dictionary’s search field. Say “Search the web for monsoon in Mumbai” to use your default browser. **Stop** cancels the remaining steps. Controls vary by app. [Check supported actions and approval settings](docs/cowork.md).

## What Sarvam does

Saaras transcribes speech. Sarvam 105B explains topics and checks Cowork plans. Prism helps choose a visual, Mayura translates phrases and Bulbul reads replies. [See the integrations](docs/sarvam.md#what-sarvam-does).

### Direct Sarvam and privacy

Add your own key under **Settings → Accounts** and select Sarvam under **General → Model**. Direct sessions can send audio, questions and tool results to Sarvam and may incur charges. Memory learning is on by default. [Review data sharing](docs/sarvam.md#direct-sarvam-and-privacy).

### Mitra Cloud

[Cloud access](docs/sarvam.md#mitra-cloud) is optional. The shared examples and preference sync are separate from Sarvam authentication. See [Integrations](docs/sarvam.md#integrations) for web search, Voice Agents, Content Studio and Indus Cowork.

## Development

Use Xcode with Swift 6.2 or later, Node 24 and npm. Quit any running copy, then run `./script/build_and_run.sh --verify` from the repository root. [Build, test and package Mitra](docs/development.md).

Built for the Open Initiative track of the Sarvam Year-End Hackathon. [MIT license](LICENSE)
