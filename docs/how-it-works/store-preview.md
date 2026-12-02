# Store preview videos

**Status:** Built.

> The video at the top of the App Store page, for iPhone and Mac, recorded from Dom Test on the sample letters (a made-up US household), never a real folder.

## How it works
- `scripts/store-preview.sh ios`: builds Dom Test, boots its own "Dom Preview" Simulator (iPhone 17 Pro Max, light, 9:41), records the screen with `simctl io recordVideo` while the `StorePreview` UI test taps through on a copy of `Samples/Dom`: Inbox, the Tallow Creek electric bill, File, Upcoming, the Car folder, back to Inbox. The test writes one time mark per scene.
- `scripts/store-preview.sh mac`: one sample letter (the Juniper Lane Dental bill) goes back into Inbox as a fresh scan, and Dom Test on this Mac reads it for real with Ollama (`DOM_PREVIEW_MODEL`, default `mistral:latest`). `-DomPreviewTour` (Dom Test only) sizes the window to 1280 × 720, makes this Mac the reader, waits for the reading, then shows the letter, Upcoming and the Car folder, writing its window's place and a time mark per scene; `screencapture -v` records that part of the screen. Needs Ollama running and Screen Recording allowed for the app that runs the script.
- `scripts/store-preview.py` cuts each scene from its mark, adds one caption in a paper band at the top, and writes Apple's format: H.264, 30 fps, a silent stereo AAC track, 15 to 30 s. Waits are cut, never sped up. Scenes and captions live in its `SCENES`.
- Output, committed: `fastlane/previews/ios/en-US/01-preview.mp4` (886 × 1920, the 6.9" set Apple scales down) and `fastlane/previews/mac/en-US/01-preview.mp4` (1920 × 1080).
- Upload, on the owner's go only: `fastlane ios previews version:<x.y>` and `fastlane mac previews version:<x.y>` replace that version's preview with the cover picture at 5 s. Never submitted for review.

## Do / Don't
- Only footage of the app: no hands, no device frame, no outside pictures, no prices (Apple's preview rules).
- No real name, company, address or amount on screen. The Mac reads a made-up letter; the to-do it makes lands in the "Dom Test" list.
- One build at a time on a shared Mac: the script waits while another `xcodebuild` runs.

## Header and search pictures
- New on the iOS 27 and iPadOS 27 store page (not the Mac): a header (3840 × 1646) and a search results picture (3840 × 2560). `scripts/store-art.py` makes both from the raw Inbox screenshot (`scripts/screenshots.sh`): `fastlane/store-art/header.png` and `search.png`, still, no alpha.
- The store crops them per device and orientation; only Apple's centred art safe area is always shown (header 1646 × 661 at 1097, 493; search 2168 × 1030 at 836, 765). Everything that must be seen sits in it; `build/store-art/*-safe.png` outlines it for checking. Check every device in App Store Connect's Preview before submitting.
