# Store screenshots

**Status:** Built.

> The App Store pictures, made from the sample letters (a made-up US household), never a real folder.

## How it works
- `scripts/screenshots.sh`: builds Dom Test, sets the iPhone 17 Pro Max Simulator's (or `DOM_SHOT_DEVICE`'s) status bar to 9:41, and runs the `StoreScreenshots` UI test in light and dark on a copy of `Samples/Dom` with the made-up calendar, in US English. Raw PNGs go to `build/screenshots/iphone-6.9/<light|dark>/`. `scripts/screenshots.sh duo` does the same on the iPhone Duo Simulator's big inner screen (open the Duo first in Simulator › Device › Posture; no command sets the fold) into `build/screenshots/iphone-duo/`, and stops if the shots came from the small outer screen.
- `scripts/mac-screenshots.sh`: Dom Test on the Mac steps through a letter, Upcoming and the Car folder (`-DomWindowShots`, Dom Test only) and the script captures just its window after each (`screencapture -l`), into `build/screenshots/mac/<light|dark>/`; then the app quits. A real capture, so the sidebar glass and the letter's page show; no menu bar, Dock or shadow. Needs Screen Recording allowed for the app that runs the script.
- `scripts/store-assets.py` frames the light set: paper ground, a muted kicker, an ink headline with one word in Dom blue, the screen with a soft shadow, bleeding off the bottom. Headlines live in its `CAPTIONS`. Output, committed: `fastlane/screenshots/ios/en-US/` (1320 × 2868, the iPhone 6.9" set), `fastlane/screenshots/ios-duo/en-US/` (2853 × 2007, App Store Connect's iPhone Duo slot, inner screen) and `fastlane/screenshots/mac/en-US/` (2880 × 1800).
- Upload, on the owner's go only: `fastlane ios screenshots version:<x.y>` (the 6.9" and the iPhone Duo sets; `only:duo` or `only:iphone` for one) and `fastlane mac screenshots version:<x.y>` replace that version's screenshots. No metadata, no binary, never submitted for review.
- The sample letters and their cards (a car, a home, "Me" in Health, Bank & Tax and Other, an employer) change in `SampleLetterMaker` (`DOM_MAKE_SAMPLE_LETTERS=1`), which fills the cards through the reader's own card code; take the screenshots again after.

## Do / Don't
- No real name, company, address or amount in any shot. Every sender in `Samples/Dom` is invented.
- One build at a time on a shared Mac: both scripts wait while another `xcodebuild` runs.
