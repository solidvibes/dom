# Explain a letter with Claude, on my tap

**Date:** 2026-12-05
**Who decided:** mine
**Changes:** `docs/intent.md` "Never send a document to an outside service" gets one written exception.

## Context
The local AI reads letters well enough to sort them, but it can't explain a hard German letter in plain English or Bulgarian. Claude can.

## Decision
- Default stays local: sorting, reading and checks never leave my devices.
- One exception: an "Explain this letter" button. On my tap, Dom shows me the cleaned text first (names, addresses, IBANs, ID, tax and customer numbers, birth dates replaced by placeholders), and only after I confirm sends that one letter's cleaned text, never the scan or PDF, to Claude (Anthropic API). The answer comes in English or Bulgarian and is not stored outside my devices.
- Never automatic, never in the background, never for more than one letter at a time.
- The API key lives only in the Keychain, typed by me. Prepaid API credit, not a subscription.
- A security review before it ships.

## Why
Understanding a letter is the part I still need help with; one cleaned letter on my tap keeps the risk small and visible.

## Trade-off
Cleaned text still reaches Anthropic (deleted within 30 days; not used for training by default). Cleaning can miss something; I see the text before it goes.
