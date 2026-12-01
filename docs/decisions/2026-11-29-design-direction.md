# Dom's look: Warm Studio, simpler, with first-page pictures

**Date:** 2026-11-29
**Who decided:** mine (the owner)
**Plan:** docs/plans/2026-11-29-app-redesign.md
**Supersedes:** the Look row of `docs/stack.md` (Apple's standard look, black and white, blue accent here and there)

## Context

The owner asked for a better-looking app: the Document screen felt "minimal and boring" and the Mac window needed more care. Three directions were shown side by side (A Warm Studio, B Ledger, C Night), each with a palette, a type pair, a mood and an iPhone Inbox and Mac window drawn in it.

## Decision

A · Warm Studio, with the owner's changes: "warm studio, but simpler and more spacing. put some visuals on cards with PDFs as well." Warm paper and ink, Dom blue only as the to-do dot and for selection, SF Pro semibold headings, flat cards, sentences, a small first-page picture on every letter card. Details in `docs/design/direction.md`.

## Why

The owner's words above. Calm and premium with very little data on screen, and the same family as Rather's Warm Studio, whose light and dark values are already worked out.

## Alternatives

- B · Ledger (white, black rules, big numbers in columns): not picked.
- C · Night (black, condensed type, a ring of counts): not picked.
- Keeping Apple's standard look: the owner wanted more character.

## What it means

- Blue no longer means "you can tap this". Ink does: buttons, switches and the Scan button are ink. Blue is the to-do dot and what is selected.
- Secondary text becomes Muted (`#716A63` light, `#9A928A` dark) instead of the grey from `2026-11-01-darker-secondary-text.md`. That decision's rule holds: it still reads at 4.5:1 or more on every background it sits on (4.64:1 on Surface, the lowest).
- Cards are flat Surface, no glass. Liquid Glass stays on the tab bar, toolbars and the Scan button.
- The app needs a small picture of each letter's first page; how it gets one without the iPhone downloading PDFs is in the plan.
- Reversing it means changing the theme values in `docs/design/system.md` and `Apps/Shared/DomTheme.swift`; no data changes.
