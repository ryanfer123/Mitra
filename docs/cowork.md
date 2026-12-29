# Cowork on Mac

## Mac controls

Mitra requires a Sarvam key in **Settings → Accounts**. Browser searches use the browser’s search engine. To bring live results into a chat, set up [Sarvam Managed Agents](sarvam.md#integrations) separately.

Mac controls are experimental. Review actions in the notch. The blue Mitra pointer moves to the app, window or control that macOS identifies. Your mouse stays free. **Reduce Motion** turns off the glide. If an app supplies no position, Mitra skips the marker.

- **Search.** Enable Accessibility for the running copy of Mitra. Say “Search the web for monsoon in Mumbai” to use the default browser or name a browser explicitly. Mitra opens a new tab, checks for an empty address bar outside page content, verifies the literal search text, then submits once. It checks the resulting HTTPS query when the browser exposes it. An unverified result can still mean the browser sent the request. In native apps Mitra can reuse an exact match or replace a previous query in a single search field. It stops if the app, field or original value changes. Some apps require pressing Return yourself.
- **Window layouts and menus.** Sarvam checks the requested action before macOS Accessibility operates the windows. Mitra rechecks hidden apps while finding and moving windows.
- **Quit.** Confirm the exact app name before Mitra asks it to quit. If a save prompt appears, choose what to do in the app.
- **Navigation.** Try “Open Activity Monitor and select Memory.” Mitra looks for a single matching tab or toolbar control in a supported native window. [Recognized names and control types](../app/Sources/MitraCore/NamedControl.swift) are limited.

## Customize the dashboard

Open **Settings → Dashboard**. Drag the preview to move the open dashboard, or set its horizontal position and distance from the top. **Reset position** restores the fit reported by macOS. The opening area stays at the camera or the top edge of an external display.

Choose three shortcuts under **Quick access**. Picking a shortcut twice swaps its position.

Click **Cowork**, say what you want, then click **Stop**. You can also type the request or hold **Control + Option** and speak. Mitra routes the request automatically. [Explore examples on the website](https://mitra-mac.vercel.app/#examples).

| Try saying | What to expect |
| --- | --- |
| “Open hotels in Mumbai for me on Brave.” | Watch Mitra submit the query through Brave’s address bar. |
| “Open Dictionary and search for orbit.” | Mitra types into the search field. Dictionary shows the matches as you type. |
| “Close Calculator.” | Confirm the exact app in the notch. Mitra requests a normal quit and checks whether the app exited. It leaves save prompts to you. |
| “Open Calculator and Clock side by side.” | Mitra checks both apps before opening the windows. Some apps have a minimum width. |
| “Open Calendar and schedule a design review on January 5 at 3 pm in Studio B. Remind me 25 minutes before.” | Review one Calendar event and one reminder together. Choose Cancel to test without saving. |
| “Open Notes and write a packing list for a two-day hike in the rain.” | Review the title and text before creating the note. |
| “Open Mail and draft a thank-you email. Leave the recipient blank.” | Review the draft. You decide whether to send it in Mail. |
| “Show me the stopwatch.” | Open the Stopwatch tab in Clock and leave the timer untouched. |

### Search two apps in one request

With Brave installed, press **Option + Space** and try the following request.

> Open Brave and search for monsoon in Mumbai, then open Dictionary and search for monsoon, then put them side by side.

1. Review the searches and window layout together in the notch. Choose **Check and run** to send the request and proposed steps to Sarvam. Execution requires confirmation of every step in order. A refusal, an incomplete response or an unavailable service stops the task.
2. Keep the target window in front while Mitra types. Compare the results in Brave with the definition in Dictionary.
3. To interrupt the task, select **Stop**. This cancels the remaining steps. Earlier searches may already have reached the app or search provider.

A request can include two to four different apps. To arrange the windows side by side, name exactly two. Try “Swap sides” once the windows are in place.

### Mixed tasks

> Search for rainfall in Pune in Brave, open Calculator, put them side by side, then focus for 20 minutes.

Review the apps, search term, layout and timer in the notch. Mitra checks all the app names first. The timer starts only after both windows are in place. A missing app, an unavailable control or a failed search stops the remaining steps.

You can also ask for a named tab and reuse a search term. For example, “Open Activity Monitor and select Memory, then open Brave and search for virtual memory, then look up the same term in Dictionary.” The second search reuses the words you supplied. It doesn't copy text from the results.

### Arrange two apps

1. Ask “Open VS Code and Clock side by side and start a 25-minute focus timer.” You can substitute two installed apps. Mitra starts the timer after checking both window positions.
2. Say “Swap sides” or “Replace the right app with Calculator.” Mitra leaves the replaced app open.
3. Say “Stop focus” to end the timer. Expand the original request in **Recent conversations** to review the changes.

The window pair expires after five minutes without a layout change. **New chat** clears it immediately. If one window needs more than half the screen, Mitra tries an uneven split. When both windows cannot fit, it attempts to restore their original positions and skips the timer. [Try the browser preview](https://mitra-mac.vercel.app/?example=workspace#examples).

<p align="center">
  <img src="images/mitra-focus.png" width="640" alt="Paused focus timer with Resume and End focus in the notch dashboard">
</p>

### Follow up on a request

Long requests wrap as you type. Press **Shift + Return** for a new line and **Return** to ask. The field grows to six lines, then scrolls.

To try a correction, cancel the design review preview and say “Actually move it to 4:30 pm and keep the same reminder.” Check for Studio B and a 4:05 pm reminder. Expand the original question under **Recent conversations** to see both turns. **New chat** resets the context. Corrections prepare a fresh preview and leave saved events unchanged.

### Local text and icon recognition

In **Settings → Cowork**, turn on **Recognize text and icons**. This is optional and starts off. It requires both Accessibility and Screen Recording. Changing this setting stops a running Mac task. When screen access is unverified, use **Settings → Screen → Check Access**. Mitra leaves the system permission request to that explicit check. It can still use named controls without taking a screenshot. If macOS refuses capture, Mitra waits for a new grant or a successful check before trying again.

Mitra looks for a matching Accessibility control in the approved app. If its name is missing, Mitra can check the focused window for text or an icon and verify the position again before pressing. It stops on conflicting matches, secure input or excluded apps. Images and recognized text stay on the Mac. Browser searches require a verified address bar. A tooltip or action description can identify an unfamiliar search icon. Conflicting labels stop that match.

With recognition on, [Sarvam 105B chooses the next step](../app/Sources/MitraCore/VisualPlan.swift) from a short list of safe actions. The extra requests use status categories such as “layout changed” and “search field is empty” and can incur charges. Mitra can wait for a redraw, scan a fresh frame, or check the lens and handle of a dark toolbar magnifier. It rebuilds the control list after a redraw and verifies the match on a fresh frame before pressing. It never retries a dispatched press or submission. A visual step allows at most two rescans and five planning decisions, plus one final check before typing in a search field. If Sarvam is unreachable or busy at that final check, the approved search continues on the Mac. If Sarvam says to stop, or rejects the key or credit balance, Mitra stops. Each step has 45 seconds. Press Esc to stop.

Try “Open Music and click the magnifying glass icon.” The local matcher covers 35 navigation categories, including Files, Documents, Mail, Playlists and Network. Custom artwork can still be missed.

For a name specific to an app, say the word “tab” as in “Open Sample Reader and select the Reading Queue tab.” The app must expose a selectable tab inside a native tab group. A button or a heading with the same text does not qualify. To narrow a match, try “Open Sample Reader and select the Reading Queue tab on the right.” The control must fit entirely in that half of the window. The same rule works for left, top and bottom.

#### Check the feature with a sample window

Run `bash script/sample-reader/verify.sh` to exercise recognition on generated controls without reading the screen or changing permissions. This checks the target and selected state inside the fixture. It skips the system window picker and cross-process Accessibility.

For a manual test, run `bash script/sample-reader/build.sh` from the repository root. Open `build/fixtures/Sample Reader.app`. The four tabs expose their position and selection state to Accessibility, with no names. Two display icons and two display text.

1. With recognition off, ask “Open Sample Reader and select Library.” The first section should stay selected.
2. Turn recognition on and repeat the request. Check that the second section opens.
3. Ask “Open Sample Reader and select Home.” Check that the first section returns.
4. Ask “Open Sample Reader and select Files.” The folder icon should open the third section.
5. Ask “Open Sample Reader and select the Reading Queue tab.” Check that the fourth section opens.
6. Ask for Downloads, which is absent. The selection should stay unchanged.
7. Restore your previous recognition setting and close Sample Reader.

For a delayed control, run `bash script/sample-reader/build.sh --delayed` and place the resulting Delayed Reader app in your Applications folder. With the fixture closed, ask “Open Delayed Reader and select Files.” Its third tab initially says “Loading” and changes to a folder. Check that Cowork opens the third section only after the icon appears.

#### Alternate search buttons and existing text

Run `bash script/field-lab/verify.sh` for an offscreen AppKit check of toolbar hints, conflicting actions, populated queries and repeated searches. To exercise cross-process Accessibility, run `bash script/field-lab/build.sh` and open `build/fixtures/Field Lab.app`. Use one instance per fixture. Ask “Open Field Lab and search for rainfall.” The toolbar should reveal a field and replace “old query” with “rainfall” exactly once. Check the same request again, then try “मुंबई”. No website, document or user account is involved in the fixture.

### App compatibility

App lookup checks standard Applications folders, local drives and running apps. Try a full app name if a shortcut fails. In-app control depends on the menus and controls each app exposes to macOS. Standard menu requests such as “Open Calculator and show About” can work without sending a screenshot.

<p align="center">
  <img src="images/mitra-dashboard.png" width="49%" alt="Drag the dashboard preview or change the three quick access buttons">
  <img src="images/mitra-cowork.png" width="49%" alt="Choose how Mitra asks for approval before controlling Mac apps">
</p>

## Guided actions with Sarvam

<p align="center">
  <img src="images/mitra-cowork-approval.png" width="640" alt="Mitra asks for one approval to open Clock and select Stopwatch">
</p>

If your Sarvam key is already in a local file, open **Settings → Accounts**. With no key saved, choose **Import from .env** in the Sarvam key field. Mitra reads only the SARVAM_API_KEY assignment, checks it and saves it to macOS Keychain. Never share or commit the file. After installing a new ad hoc build, macOS may require you to enable the installed copy of Mitra again in Accessibility.

1. In **Settings → Cowork**, leave **Ask for approval** selected. Enable Accessibility under **Permissions** for the installed copy of Mitra and connect Sarvam under **Accounts**.
2. Hold **Control + Option** and say **“Use my Mac to open Clock and show the stopwatch.”**
3. Choose **Show Stopwatch**. One approval covers opening Clock and selecting that tab. Mitra checks which tab is selected before reporting success. The stopwatch stays stopped if it was stopped.

For other guided actions, review what will be shared. After approval, [Sarvam proposes one action](../app/Sources/MitraCore/MacPlan.swift) from the available controls. Mitra [rechecks the app and control](../app/Sources/Mitra/Local/MacControls.swift) before acting. Press **Esc** or **Stop** in the notch to cancel future steps.

For a named Clock tab, Mitra sends only the request and the relevant app or tab choices to Sarvam. Once Sarvam selects **Open Clock**, Mitra reads the new window locally and selects the approved tab without a second model request. It can use Clock’s **View** menu if the toolbar control is unavailable. This task needs no screen recording permission.

| Setting | What happens |
| --- | --- |
| Ask for approval | Review each step. For Clock navigation, one approval covers opening Clock and selecting the named tab. This is the default. |
| Approve for me | Check the request once. Mitra can open the named apps and navigate recognized views. It asks before edits. |
| Full access | Explicit opt-in. Each task sends the request and controls to Sarvam immediately. Mitra can also type in supported empty fields and operate [recognized controls](../app/Sources/MitraCore/MacApproval.swift) without another prompt. |

<p align="center"><img src="images/mitra-permissions.png" width="610" alt="Permissions for Accessibility, microphone and screen access"></p>
<p align="center"><img src="images/mitra-mac-step.png" width="420" alt="Step 2 asks to type Gateway of India, Mumbai into Maps search"></p>

Name the apps in your request. The guided planner supports Calculator, Calendar, Clock, Freeform, Maps, Notes, Reminders, Stocks, TextEdit and Weather. Each task is limited to eight actions. Available buttons vary by app, language and window. Unknown actions need review or are refused. Changing the permission level stops the task. These preferences stay on this Mac and do not authorize other tools, scripts or shell commands.

Sarvam receives the goal, supported app names, eligible control labels and completed steps, including text entered by Mitra. Labels can contain private data. The planner excludes screenshots, clipboard contents and existing text field values. macOS permissions and hidden apps still apply.

## Other Mac tools

- **Focus.** Ask “Focus for 25 minutes.” Hover over the countdown or click the notch to pause, resume or end the timer inside Mitra. It persists across launches and defers Mitra job notices. System notifications are unchanged.
- **Coding apps.** Enable **Settings → General → Show running coding apps** to switch to recognized editors from the notch. The icons indicate running apps. Only Mitra jobs report progress or questions.
- **Calendar and Reminders.** Ask “Schedule a design review tomorrow at 3 pm and remind me 15 minutes before.” Review both together. **Undo** removes the items created by that action.
- **Mail.** Ask for an email draft. Review the recipient and text before opening the draft in Mail. Sending remains manual.
- **Document AI.** Ask “Scan documents” or “Read a document”, then select a language and a PDF of up to 20 pages, PNG or JPEG up to 10 MB. **Send to Sarvam** uploads that file. Stopping ends local polling, while the [remote job](../app/Sources/MitraCore/DocumentParse.swift) may continue.
- **Token Factory.** Select **Gemma 4 31B** under **Settings → General → Model** for text and tools with Sarvam. The Mac task planner uses this choice or defaults to Sarvam 105B Conversations.

## Design references and verification

[OpenAI’s Skydive guide](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows), [Open Skydive](https://github.com/Anil-matcha/open-skydive) and [Steelman’s implementation](https://github.com/Steelman-Labs/open-skydive) informed the review and observation loop. Mitra constrains the model to current Accessibility choices, checks the window again just before acting, and reads fresh choices after a step. Existing search values stay local. A guided replacement needs explicit review even in Full access. It never clears arbitrary populated text fields.

To check a build without uploading personal information, run the sample reader fixture above. For an interactive test, use a disposable search query, switch windows while the pointer moves, and confirm Mitra stops. Then request “Scan documents” and cancel the file picker. No display recording is needed for that request. **Settings → Screen → Check Access** uses ScreenCaptureKit directly. A failed passive check alone no longer means permission was denied.

### Testing a local update

Use the same Apple Development signing identity for successive local builds when available. Set `MITRA_SIGN_IDENTITY` to its name or certificate fingerprint before running `script/build_and_run.sh` or `script/release.sh`. Both scripts default to ad hoc signing. A changed signature can leave an enabled privacy entry pointing to the previous build. [Apple explains how macOS identifies an app](https://developer.apple.com/forums/thread/739988).

If Keychain asks for access, check the app name in the macOS dialog. In Mitra, check **Settings → Permissions** and **Settings → Screen → Check Access**. If the check reports denial even with the toggle on, reveal the running copy in Finder, replace only its stale entry in the relevant System Settings panel, reopen Mitra, and check again. The display check does not take a screenshot. Document selection does not need screen access.

For a paid regression check with a configured environment, run `MITRA_LIVE_COWORK=1 swift test --package-path app --filter LiveCoworkTests`. It sends nine synthetic comparisons to Sarvam and checks both agreement and rejection. It does not drive the desktop. The normal suite skips these requests.

[Back to Mitra](../README.md) &nbsp; [Using Mitra](guide.md) &nbsp; [Sarvam and privacy](sarvam.md) &nbsp; [Development](development.md)
