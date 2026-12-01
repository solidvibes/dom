# Website

**Status:** Built.

> One calm page that says what Dom does for you, plus the privacy and support pages the App Store needs.

## Intent
People who find Dom see what it does (sorting letters, PDFs and photos), how it feels and that their documents never leave their devices and their own iCloud. The GitHub README explains how it is built; the site doesn't repeat it.

## How it works
- Address: `dom.solidvibes.dev`. Pages: `/` (landing), `/privacy/`, `/support/`, and a 404. The store listing links to the privacy and support pages.
- Code: `site/` in this repo. Cloudflare builds and serves it (Workers Builds, a Worker with only static files): a merge to `main` puts it live; a branch gets its own preview link. No Cloudflare token sits in GitHub. Only the owner pushes branches, because Cloudflare's build token can deploy any Worker in the account.
- No JavaScript, no web fonts, no cookies, no analytics. Light and dark follow the system.
- Motion is CSS only: six labels take turns over the hero picture (sender, folder, due date, To pay, reminder, Filed), and How it works steps through Scan → Named → Filed → Reminded every 4 seconds. With Reduce Motion the labels stand still (three of them) and the four pictures sit side by side.
- Look: Dom's Warm Studio colours; Liquid Glass only on the nav and two callouts on the hero picture. Only Ink text and the Dom blue dot on glass; glass turns solid with Reduce Transparency or Increase Contrast. App Store badges sit on flat paper.
- Store state lives in one file (`store.ts`): the App Store link and app ID (one app for iPhone and Mac, so one App Store badge and one Mac App Store badge to the same app) and whether the repo is public. Until the app is in the stores: "Coming to the App Store", no GitHub links, no "open source". One change flips all of it at launch.
- Screenshots come only from the sample letters in `Samples/Dom` (a made-up US household), taken by `scripts/screenshots.sh` (raw light and dark), never a real folder. The Scan picture is the sample electric bill's first page. The build fails if a real name from the private test letters, or "Dom Sorter", shows up.

## Do / Don't
- Never show a rating, review, testimonial or user count.
- Never name or show the owner. The seller is "Solid Vibes, a brand of Stojanov Ventures UG (haftungsbeschränkt)", with `hello@stojanovventures.com` and the Impressum link.
- Every privacy sentence must match the code; change both together. "Dom uses only models that run on your Mac" holds because Dom refuses cloud models. The model download size on the page (2.3 GB) matches `BuiltInModel.qwen3`; change both together.
- Say "Dom on your Mac", never "Dom Sorter".
