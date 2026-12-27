# Sarvam and privacy

## Direct Sarvam and privacy

For live Sarvam transcription, speech and conversational visual edits, select Sarvam under **Settings → General → Model** and add your own key under **Settings → Accounts**. Direct voice sessions can send audio, questions, relevant tool results and reply text to Sarvam. Usage may incur charges. The installer contains no Sarvam key.

**Settings → Memory → Learn from conversations** is on by default. When configured, Sarvam 105B can review conversation content for details to remember even if another model answers. Memory files are plain text on this Mac. Turning learning off leaves existing notes in place.

For local dictation, grant Microphone and Speech Recognition. Accessibility enables broader keyboard handling. Without it, global Escape may be unavailable. Right-click the launcher microphone for a spoken test. For **Capture text** and full-display reading, allow Screen Recording. For a single window, type “Explain a window” in Mitra when macOS offers a picker. Review excluded apps in **Settings → Screen**. Mitra keeps screen summaries on the Mac. A spoken command can still go through the configured transcription provider.

If macOS shows Mitra enabled but Capture Text fails, choose **Settings → Screen → Check Access**. This asks macOS for a list of displays without taking a screenshot. If macOS declines, use **Show this copy of Mitra in Finder** to identify the running app. Remove the old Mitra entry from Screen & System Audio Recording and add this copy, then reopen it. You can also press **⇧⌃⌘4**, drag over text and choose **Read copied image**.

## What Sarvam does

| When you… | What runs in a direct Sarvam session |
| --- | --- |
| Hold Control and Option to speak | [Saaras](../helper/src/speech/sarvam.ts) transcribes the audio. |
| Ask “What language is this: तुम्ही कसे आहात?” | [Sarvam Language Identification](https://docs.sarvam.ai/api/api-guides-tutorials/text-processing/language-detection) checks the phrase. Mitra shows the language and script. Hide the answer to practise recognizing it. |
| Ask for a visual explanation | Explicit “Explain visually how…” prompts turn Sarvam’s steps into an interactive card. For other eligible prompts [Prism](../helper/src/models/visualAnswer.ts) can recommend a process diagram, comparison or spatial view. A low-confidence or late decision leaves the usual assistant in control. |
| Explore a new topic | [Sarvam 105B Conversations](../helper/src/models/sarvam.ts) writes the explanation and structured drawing instructions. Mitra renders the graphics on your Mac. |
| Ask to translate a short phrase | [Mayura](../helper/src/models/visualAnswer.ts) translates the phrase. Mitra shows the original alongside it and speaks the result. If translation is unavailable, the regular chat model can answer. |
| Ask Cowork to search in two apps | When connected, [Sarvam checks the search steps](../app/Sources/MitraCore/WorkspaceSequence.swift) against your request. Only you supply app names and queries. |
| Listen or interrupt | [Bulbul](../helper/src/speech/sarvamVoice.ts) speaks the response. Hold the shortcut again to interrupt. |

[The turn handler](../helper/src/turn.ts) selects between the model and specialized tools. The phrase translator recognizes requests targeting Bengali, Gujarati, Hindi, Kannada, Malayalam, Marathi, Odia, Punjabi, Tamil and Telugu, as well as English. This is the set of configured languages. Live speech quality has not been verified for every language.

Built-in diagrams and 3D lessons use authored scenes so they open without waiting for a chat completion. Sightseeing photos come from external sources. Mitra does not synthesize photorealistic images.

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

Open **Settings → Cloud**. You can use Mitra without signing in. The current email sender only delivers to project team members. [See the email setup guide](cloud.md#email-confirmation).

If the confirmation link opened localhost, try signing in. If your email is still unconfirmed, enter it and select **Resend confirmation email**. Open only the newest link.

- **Shared library.** Select **Load shared examples** to fetch published prompts through Render. Select one to edit it in the launcher. Press **Return** or click the send arrow when ready. Choose **Refresh examples** to update the list.
- **Private settings.** Create an account, confirm your email and sign in. **Save to cloud** stores your model and voice choices in Supabase. **Restore on this Mac** applies those choices on another Mac. Sign-in lasts for the current app session.
- **Hosted Sarvam.** Approved accounts can enable **Use hosted Sarvam for questions** without supplying a personal provider key. The gateway sends only the current text question to Sarvam 105B Conversations. Each question stands alone. The default allowance is 10 requests per UTC day. Approval is manual.

The gateway runs on Render’s free tier and may take time to wake up. Supabase stores published examples, account information, the two preferences and a daily usage counter for approved accounts. The gateway does not save question text or answers. [Cloud setup and access controls](cloud.md).

[Back to Mitra](../README.md) &nbsp; [Using Mitra](guide.md) &nbsp; [Cowork](cowork.md) &nbsp; [Development](development.md)
