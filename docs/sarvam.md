# Sarvam and privacy

## Direct Sarvam and privacy

Connect your Sarvam key under **Settings → Accounts**. Mitra requires a configured key for assistant commands, including local tools. Local calculations, file enumeration, graphics and OCR stay on the Mac. AI requests use Sarvam. Voice, questions, approved text, tool results and replies can go to Sarvam and may incur charges. No key ships in the installer.

**Settings → Memory → Learn from conversations** is on by default. When configured, Sarvam 105B can review conversation content for details to remember when you use a different Sarvam-hosted model. Memory files are plain text on this Mac. Turning learning off leaves existing notes in place.

For dictation, grant Microphone access. Accessibility enables global keys and app controls. Capture text and full-display reading require Screen Recording. A window picker is available for “Explain a window”. Review exclusions under **Settings → Screen**. Mitra recognizes text locally. It lets you edit the text before sending it for explanation. Speech synthesis also sends the text to Sarvam.

If macOS shows Mitra enabled but Capture Text fails, choose **Settings → Screen → Check Access**. This asks macOS for a list of displays without taking a screenshot. If macOS declines, use **Show this copy of Mitra in Finder** to identify the running app. Remove the old Mitra entry from Screen & System Audio Recording and add this copy, then reopen it. You can also press **⇧⌃⌘4**, drag over text and choose **Read copied image**.

## What Sarvam does

| When you… | What runs in a direct Sarvam session |
| --- | --- |
| Hold Control and Option to speak | [Saaras](../helper/src/speech/sarvam.ts) transcribes the audio. |
| Ask “What language is this: तुम्ही कसे आहात?” | [Sarvam Language Identification](https://docs.sarvam.ai/api/api-guides-tutorials/text-processing/language-detection) checks the phrase. Mitra shows the language and script. Hide the answer to practise recognizing it. |
| Ask for a visual explanation | Explicit “Explain visually how…” prompts turn Sarvam’s steps into an interactive card. For other eligible prompts [Prism](../helper/src/models/visualAnswer.ts) can recommend a process diagram, comparison or spatial view. A low-confidence or late decision leaves the usual assistant in control. |
| Explore a new topic | [Sarvam 105B Conversations](../helper/src/models/sarvam.ts) writes the explanation and structured drawing instructions. Mitra renders the graphics on your Mac. |
| Ask to translate a short phrase | [Mayura](../helper/src/models/visualAnswer.ts) translates the phrase. Mitra shows the original alongside it and speaks the result. If translation is unavailable, the regular chat model can answer. |
| Ask Cowork to search in two apps | [Sarvam checks the search steps](../app/Sources/MitraCore/WorkspaceSequence.swift) against your request. Only you supply app names and queries. |
| Listen or interrupt | [Bulbul](../helper/src/speech/sarvamVoice.ts) speaks the response. Hold the shortcut again to interrupt. |

[The turn handler](../helper/src/turn.ts) selects between the model and specialized tools. The phrase translator recognizes requests targeting Bengali, Gujarati, Hindi, Kannada, Malayalam, Marathi, Odia, Punjabi, Tamil and Telugu, as well as English. This is the set of configured languages. Live speech quality has not been verified for every language.

Built-in diagrams and 3D lessons use authored scenes so they open without waiting for a chat completion. Sightseeing photos come from external sources. Mitra does not synthesize photorealistic images.

## Integrations

Open **Settings → Integrations** after connecting your Sarvam account. Availability depends on your account and workspace. These actions can incur charges.

- **Web search** uses [Managed Agents](https://docs.sarvam.ai/managed-agents/quickstart). **Create and deploy search agent** creates a remote search agent with [web search](https://docs.sarvam.ai/managed-agents/features/built-in-tools) as its only enabled built-in tool. Chat and research use a fresh session for each lookup. Mitra filters suggested links against the search tool output. Disconnecting removes the ID locally. Manage any remote agents, drafts and sessions in Sarvam. Explicit browser searches work independently.
- **Voice Agents** lists deployment names and statuses for the organisation and workspace IDs you enter. Choose **Talk** on a [deployment](https://docs.sarvam.ai/openapi/voice-agents.json) to start a [live voice session](https://docs.sarvam.ai/voice-agents/deploy/sdks/web) for up to 90 seconds. Use a test agent you trust. Its integrations and logging may be active. Mitra places no phone calls.
- **Content Studio** offers three tools. **Voiceover** uses [Bulbul](https://docs.sarvam.ai/api-reference/text-to-speech/convert) to create a WAV from a script of up to 2,500 characters. **Transcript** sends a WAV or MP3 of up to 30 seconds and 12 MB to [Saaras v4](https://docs.sarvam.ai/api/api-guides-tutorials/speech-to-text/rest-api) and lets you edit and save the text. Save the result before leaving the pane. **Dub recording** sends a single-speaker recording to [Sarvam Dubbing](https://docs.sarvam.ai/creative/api/dubbing/overview) after you choose **Send and dub**. It uses a preset voice with cloning disabled. Keep the job ID and target language to check the audio export later. Stopping polling leaves the remote job running.
- **Indus Cowork** lets you write a task brief. **Refine with Sarvam** sends it to Sarvam 105B for an editable draft. Review or undo the changes. **Copy brief and open Indus Cowork** copies the text and opens [Sarvam’s web workspace](https://www.sarvam.ai/products/indus-cowork). Sign in, paste and submit there. Mitra never places a key in the browser. This handoff is separate from local Mac controls.

## Choose a voice

Open **Settings → Voice**. Search for a speaker or style. Click the play button to audition a sample, then select the name to use it. The hackathon demo uses Sarvam’s latest TTS model. The expressive option appears on separately enabled installations. The installer includes no provider credentials or private model configuration.

<p align="center"><img src="images/mitra-voice.png" width="465" alt="Voice settings with a selected speaker, preview controls and a searchable list of styles"></p>

## Dictate into another app

Connect a direct Sarvam account in **Settings → Accounts** and enable **Dictate into other apps** under **Voice**.

1. Click a text field and hold **Shift + Option + Space** while speaking. Keep each draft under 29 seconds. Press **Esc** or click **Cancel** to discard the recording.
2. Release the keys to send the recording to [Sarvam Dictate](https://docs.sarvam.ai/api-reference/dictate/clip). Mitra chooses a formatting rule for email, chat, notes or plain text. The request contains audio and formatting instructions. It excludes the app name, screenshots, clipboard and document text.
3. Review the draft at the notch. Choose **Insert**, **Copy** or **Discard**. Insertion requires Accessibility access and the original field to remain focused. Terminals and unsupported fields offer Copy. Mitra never presses Return.

<p align="center">
  <img src="images/mitra-draft.png" width="490" alt="Reviewing a dictated message before inserting it in Notes">
</p>

## Mitra Cloud

<p align="center">
  <img src="images/mitra-cloud.png" width="46%" alt="Mitra Cloud settings with sign-in, account creation and a shared examples library">
</p>

Open **Settings → Cloud**. Signing in to Cloud is optional. Assistant commands still require your Sarvam key. The current email sender only delivers to project team members. [See the email setup guide](cloud.md#email-confirmation).

If the confirmation link opened localhost, try signing in. If your email is still unconfirmed, enter it and select **Resend confirmation email**. Open only the newest link.

- **Shared library.** Select **Load shared examples** to fetch published prompts through Render. Select one to edit it in the launcher. Press **Return** or click the send arrow when ready. Choose **Refresh examples** to update the list.
- **Private settings.** Create an account, confirm your email and sign in. **Save to cloud** stores your model and voice choices in Supabase. **Restore on this Mac** applies those choices on another Mac. Sign-in lasts for the current app session.

Hosted answers are disabled in the Sarvam-only Mac build. [Cloud setup and access controls](cloud.md).

[Back to Mitra](../README.md) &nbsp; [Using Mitra](guide.md) &nbsp; [Cowork](cowork.md) &nbsp; [Development](development.md)
