# The iPhone reads more: two readings and early checks

**Date:** 2026-12-05
**Who decided:** mine (owner defaults, option A for each: runner-ups on scans, own text wins, reminders stay the Mac's, Apple's on-device model later, chips and a sheet on the card); agent's (how: the second reading's file, findings computed and never stored, the scan day, labelled values only)
**Extends:** docs/decisions/2026-12-04-iphone-reads-first.md; respects docs/decisions/2026-12-04-numbers-decide.md

## Context
After a scan, a bill or an official decision waited for the MacBook before Dom said anything about paying or objecting. Text recognition also misreads digits now and then, and an IBAN is where a misread costs most.

## Decision
- **Read twice in one pass.** A PDF page with its own text is also read by Apple's text recognition; a paper scan keeps the runner-up readings of its lines with digits. The second reading goes to `.dom/text/<id>.second.json`, written only by the device that wrote the text, in the same read, never replaced. The AI still gets one text.
- **The own text wins.** The second reading only fills what the text lacks; a runner-up only fixes an IBAN whose checksum fails. Only two different valid IBANs count as a disagreement: then no GiroCode, and "Dom read two different IBANs on this letter. Check it against the letter."
- **Early checks, no AI.** From the saved texts each device works out a labelled total and pay-by day, the payment details and an official decision's last day to object, and never stores them. A made-up bill with "Rechnungsbetrag 84,20 EUR" and "zahlbar bis 17.12.2026" shows "€84.20 · pay by 17 Dec" on its Being read card; a decision with a one-month objection period scanned on 4 Dec shows "Object by 4 Jan".
- **Payment details on the iPhone.** With an IBAN and a total or pay-by day, the card offers **Payment details**: the rows to copy, and a GiroCode only when the letter labels a recipient ("Empfänger: Lichtwerke GmbH"). Otherwise "Your Mac adds the recipient and the GiroCode when it reads the letter."
- **Reminders stay the Mac's.** The iPhone shows the dates; the Mac makes the reminders when it reads the letter. Reminders made by the iPhone are not built.
- **Apple's on-device model is later**, in a plan of its own.

## Why
What a letter prints with a label needs no AI, so it can show seconds after the scan. Trusting the own text first and flagging only two valid IBANs keeps the noise out: spacing and small misreads differ between readings all the time, but two IBANs that both pass the checksum can't both be misreads.

## Alternatives
- A findings file written by the iPhone: a format to keep and stale values when the checks improve.
- Both readings to the AI: twice the prompt and twice the Mac's time per letter.
- Comparing every value between the readings: flags on every letter, so none would be read.
- Reminders from the iPhone, taken over by the Mac: Reminders sync can lag, and the Mac could make a second one.

## What it means
A bill or a decision shows what to pay or the last day to object right after the scan, with the MacBook closed. The iPhone and Mac apps go out together; an older Mac ignores the second reading, an older iPhone ignores the IBAN flag. Going back means dropping the chips and the sheet; the second readings are small files of Dom's own and stay.
