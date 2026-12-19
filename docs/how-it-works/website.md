# Website

**Status:** Built.

> One calm page that says what Dom does for you, plus the privacy and support pages the App Store needs.

## Intent
People who find Dom see what it does (sorting letters, PDFs and photos), how it feels, that their documents stay in their own iCloud and that they choose the AI that reads them. The GitHub README explains how it is built; the site doesn't repeat it.

## How it works
- Address: `dom.solidvibes.dev`. Pages: `/` (landing), `/privacy/`, `/support/`, and a 404. The store listing links to the privacy and support pages.
- Code: `site/` in this repo. Cloudflare builds and serves it (Workers Builds, a Worker with only static files): a merge to `main` puts it live; a branch gets its own preview link. No Cloudflare token sits in GitHub. Only the owner pushes branches, because Cloudflare's build token can deploy any Worker in the account.
- No web fonts, no cookies, no analytics. One small script (`site/public/tour.js`) plays How it works and At your desk; everything else is CSS. Light and dark follow the system.
- Top: the iPhone with labels taking turns over it (sender, folder, due date, To pay, reminder, Filed). No version numbers anywhere on the site: it shows the app as it is.
- How it works: four steps beside an iPhone Duo. The Duo unfolds from closed (its outer screen) to open as it scrolls into view (CSS scroll-driven animation); once open it is one whole picture, so no crease shows. Closed, its hinge side is nearly square, like the real one. The steps play by themselves, 5 seconds each with a filling bar, while the section is on screen; hovering, tapping or focusing a step stops it, and it starts again after 5 quiet seconds. Without the script, tapping a step still works.
- What's due, what you have, where it is: each card has a small picture of Dom drawn in HTML (Upcoming ticking a reminder, the Car folder, Search typing "insurance").
- At your desk, too: the same as How it works, mirrored and without a device: the Dom window on the left (letter, Upcoming, Car folder, and Settings › Reading with its Model menu drawn in HTML: your Ollama models or the one built into Dom), its four steps on the right, playing the same way.
- With Reduce Motion nothing moves: labels stand still, the Duo is open (on phone-sized screens it is always open), the first step of each tour shows.
- Look: Dom's Warm Studio colours; Liquid Glass only on the nav, the labels over the iPhone and the small icon tiles. Device frames are drawn in CSS, their corners and edges sized from the phone's own width so they keep their shape at any size; the screens are real screenshots. Only Ink text and the Dom blue dot on glass; glass turns solid with Reduce Transparency or Increase Contrast. The badge sits on flat paper.
- Store state lives in one file (`store.ts`): the App Store link and app ID (one app for iPhone and Mac, so one link for both) and whether the repo is public. Dom is live on the App Store, so every button and the nav pill link to that one URL and the page sets the Apple smart-app banner (`apple-itunes-app`). The structured data carries the store URL as `installUrl` and `downloadUrl`. The store button is Apple's own black US "Download on the App Store" badge (`site/public/badges/app-store.svg`), unaltered, 40 px high with a quarter of its height as clear space; the link has the label "Download Dom on the App Store".
- Screenshots come only from the sample letters in `Samples/Dom` (a made-up US household), taken by `scripts/screenshots.sh` (iPhone; `duo` for the open iPhone Duo) and `scripts/mac-screenshots.sh` (Mac, with the empty sidebar cropped off and the sample letter's page put where the window leaves it blank), raw light and dark, never a real folder. The Duo's outer screen was taken in the Simulator with the Duo closed. The build fails if a real name from the private test letters, or "Dom Sorter", shows up.

### Your choice of AI
**Status:** Built (decision `2026-12-19-mistral-reads-everything.md`, plan `docs/plans/2026-12-19-mistral-reads-everything.md`, P4b).
- The site, the privacy page and the README no longer say documents never leave or only local models read. They say: your documents stay in your own iCloud; a photo or PDF never leaves; you choose the AI that reads; with Mistral or Claude and your own key, each letter's text goes to them; Dom's own AI keeps everything on your Mac.
- The landing page's privacy section: "Your documents stay in your own iCloud.", "Nothing goes to us. You choose the AI that reads them; a photo or PDF never leaves.", and the fact "Your choice of AI". The privacy page has "Reading with Mistral or Claude (optional)": what goes, what stays local, whose key, the terms (Mistral isn't zero data retention yet).

## Do / Don't
- Never show a rating, review, testimonial or user count.
- Never name or show the owner. The seller is "Solid Vibes, a brand of Stojanov Ventures UG (haftungsbeschränkt)", with `hello@stojanovventures.com` and the Impressum link.
- Every privacy sentence must match the code; change both together. "A photo or PDF never leaves" holds because only `ClaudeClient` and `OnlineReader.swift` send anything out, and only text (guard 4). Never say documents never leave or only local models read. The model download size on the page (2.3 GB) matches `BuiltInModel.qwen3`; change both together.
- Say "Dom on your Mac", never "Dom Sorter".
