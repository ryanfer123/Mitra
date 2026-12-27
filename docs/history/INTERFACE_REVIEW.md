# Mitra question flow

Scope covers the native SwiftUI and AppKit notch launcher, local generation, and floating answer panel. The menu bar app retains the black notch and colored speech states described in the Fiever design notes. The workspace README and user-provided AGENTS instructions guided verification. This review excludes settings, remote provider output, and unrelated widgets.

| Domain | Evidence inspected | Result |
| --- | --- | --- |
| Accessibility | Native button names, focused field on Follow up, pressed state and waveform in AnswerPanel | Reviewed in the accessibility tree. VoiceOver speech remains untested. |
| Layout | AnswerPanel.swift lines 46–104, auto-sizing and scrollable content with separate footer | Tested at the default desktop size |
| Writing | AssistantView.swift lines 21–95, typed question, visual examples and contextual follow-up | One issue fixed |
| Typography | AnswerPanel.swift lines 50–75, title and wrapping body | Checked the pump question and chart |
| Colors | AnswerPanel.swift lines 120–150, tone and number pairing | A numerical contrast audit remains outstanding |
| UI | AnswerPanel.swift lines 122–151, generated flow | One issue fixed |
| Motion | AnswerPanel.swift lines 66–82 and 116, AssistantView.swift lines 81–160 | Checked source for Reduce Motion. No live system toggle test. |

| Severity | Domain | Location | Before | After | Why |
| --- | --- | --- | --- | --- | --- |
| Medium | UI | Local/AnswerPanel.swift lines 122–151 | The model picked an upward arrow for pushing a handle down | Use a labeled stage with a playback action | An incorrect direction changes the meaning |
| Medium | Writing | Local/AssistantView.swift lines 69–95 | The field asked for commands and offered one demo | Invite questions and offer Visuals with multiple examples | Users can discover open questions from the launcher |

## Verification

Ran `swift test --package-path app` and `./script/build_and_run.sh --verify`. Typed “How does a bicycle pump work? Show me the steps.” and observed progressive output. Follow up returned keyboard focus and retained the subject. Listen changed to Stop and marked the active point. Charted 80, -23, 45 and 108, and verified values and direction around zero. A first local response incorrectly attributed inflation to suction. The repeat described piston pressure more accurately. Factual accuracy remains model dependent.

## Verdict

The desktop flow works at the tested size. Further verification is needed for 200% scaling, narrow windows, VoiceOver, live Sarvam responses and variation in generated content.
