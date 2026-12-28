# Development

Use Xcode with Swift 6.2 or later, Node 24 and npm on macOS 26 or later. The active Swift target is in [app](../app/), the assistant runs in [helper](../helper/), and [panel](../panel/) renders the visuals.

From the repository root, build and launch the development app. Quit any installed copy first so only one app handles the keyboard shortcuts.

```sh
./script/build_and_run.sh --verify
```

The script creates `build/Mitra.app`, launches it and checks that the helper starts. Connect your Sarvam key in **Settings → Accounts**, then open **⌥ Space** and try **Water cycle**. For a no-key smoke test, use an isolated profile and verify that both a typed question and a Cowork action lead to Accounts.

## Run the tests

```sh
swift test --package-path app
(cd helper && npm ci && npm run typecheck && npm test)
(cd panel && npm ci && npm run typecheck && npm test)
node --test cloud/server.test.mjs script/confirmation.test.mjs script/workspace-preview.test.mjs
node script/sync-clock.mjs --check
node panel/sync-lesson.mjs --check
bash script/sample-reader/verify.sh
```

The development bundle uses your installed Node path and can reference an ignored local `.env` containing `SARVAM_API_KEY`. Rebuild after moving the checkout or Node. The release script excludes that development configuration. Provider tests use simulated responses and local loopback servers. The native OCR tests use Apple Vision on generated images. These checks do not exercise a physical microphone or a live provider account.

Run `node script/live-timings.mjs` to inspect local startup and voice timings. The [benchmark guide](../benchmarks/README.md) describes what each event measures.

## Build and verify the installer

On Apple silicon with Python 3 installed, run the following from the repository root.

```sh
./script/release.sh
./script/verify-release.sh
```

The scripts check the pinned Node archive, build the app, mount the DMG and copy it to a temporary folder. They verify the signature, start the helper with a clean home directory and render native previews. Find the DMG and SHA-256 file in `build/`.

## Historical reviews

The [engineering review](history/FIEVER_REVIEW.md) and [interface review](history/INTERFACE_REVIEW.md) describe early prototypes. For current behavior, see the [user guide](guide.md).

[Back to Mitra](../README.md) &nbsp; [Using Mitra](guide.md) &nbsp; [Cowork](cowork.md) &nbsp; [Sarvam and privacy](sarvam.md)
