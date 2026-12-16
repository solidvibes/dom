# Explain a letter

**Status:** Built.

> "Explain this letter": Claude says in plain English or Bulgarian what a letter wants, after Dom takes your details out and you've seen what goes.

## Intent
The local AI sorts letters but can't explain a hard German letter. It is one of two written exceptions to "documents never leave": one letter's cleaned text, on the owner's tap, after he has seen it (decision `docs/decisions/2026-12-05-explain-a-letter-with-claude.md`, plan `2026-12-05-explain-a-letter`). The other is reading with Mistral or Claude when the household chose it (`choosing-the-ai.md`); its Claude key is this same key, and removing it here while Claude reads moves reading to Apple's AI or Dom's own AI.

## How it works
- **Off by default.** Settings › Explain letters (iPhone: the Settings sheet; Mac: the General tab): the switch "Explain with Claude", the owner's own Claude key, and "Explain in" English or Български. With the switch on, the letter screen shows "Explain this letter" under the summary card.
- **The key** is pasted into a secure field and kept only in the Keychain, synced through iCloud Keychain to the owner's other devices, readable while the device is unlocked. It must start `sk-ant-`; an admin key (`sk-ant-admin…`) is refused. Never in the defaults, a file, the Dom folder or a log. "Remove key" asks first and removes it from every device the Keychain syncs to. Dom and Dom Test each keep their own.
- **The button's line:** no key "Add your Claude key in Settings to use this." (the button opens how to get one); no text yet "Dom hasn't read this letter's text yet." (button off); "Getting the text from iCloud…"; after an answer "Explained earlier today. Open it again." with "Show explanation".
- **The sheet:** the cleaned text first ("Send to Claude (Anthropic)?", the hidden details drawn as ink chips, VoiceOver reads "hidden IBAN 1", and "Not sent: the scan, and the 9 details above (…)"), with "Send and explain" and "Cancel". Then "Claude is reading…" with Cancel (stops waiting; the request may already have arrived), then "What this letter says": plain text, selectable, no links or Markdown, "Explained by Claude from the cleaned text, 5 Dec 2026."
- **What is sent.** Only the letter's own saved text (`.dom/text/<id>.txt`), cleaned. Never the scan or PDF, never the second reading (`.second.json`). One letter at a time, only after the owner taps Send on the preview.
- **Cleaning, on the device, with fixed rules (no model).** Placeholders: `[NAME 1]`, `[ADDRESS 1]`, `[IBAN 1]`, `[BIC 1]`, `[TAX ID 1]`, `[TAX NUMBER 1]`, `[NUMBER 1]`, `[PHONE 1]`, `[EMAIL 1]`, `[BIRTH DATE 1]`. The same value gets the same placeholder everywhere in the letter (spaces and case ignored); numbers count per kind in reading order.

  | In order | Hidden |
  |---|---|
  | Email | any email address |
  | IBAN | country code, 2 digits, 11–30 letters or digits (groups split by up to two spaces, a tab or a hyphen), whether or not the checksum holds |
  | BIC | after `BIC` or `SWIFT` |
  | Birth date | a date after `Geburtsdatum`, `Geb.-Datum`, `geboren`, `Geburtstag`, `Date of birth`, `DOB`, `born`, or right after `*` |
  | Labelled numbers | after a tax ID, tax number, customer, contract, insurance, member, staff, patient, case, payment reference, invoice, account, card, meter, ID card, passport or plate label: the rest of the value, with no validity check, up to two spaces, a tab, `, `, `; `, the next label or the line end, without the words after it that hold no digit; the next line when the label ends its line; only a value holding a digit |
  | Shapes | car plate (`M-AB 1234`), health insurance number (`A123456789`), pension insurance number (`12 150385 M 123`), court case number (`2 C 123/24`, `123 Js 4567/24`) |
  | Phone | after `Tel`, `Telefon`, `Fax`, `Mobil`, `Handy`, `Phone`; or `+`, `00` or `0` followed by 7+ digits in all |
  | Known names and addresses | the owner's names (whole, each part of 3+ letters with its particles, each half of a double name; `ä`/`ae`, `ö`/`oe`, `ü`/`ue`, `ß`/`ss`) and addresses (whole, and each part with a digit; `straße`/`str.`) |
  | Names by context | 1–3 capitalised words after `Frau`, `Herr(n)`, `Sehr geehrte(r)`, `Guten Tag`, `Hallo`, `Liebe(r)`, `Hi`, `Hello`, `Dear`, `Mr.`, `Ms.`, `z. Hd.`, `Dr.`, or after `Name:`, `Vorname:`, `Nachname:`, `Versicherungsnehmer:`, `Versicherte Person:`, `Kontoinhaber:`, `Patient:`, `Antragsteller:`, `Kind:`, `Account holder:`; never the sender, never "Damen", "Kunde", "Grüße" and the like |
  | Addresses by shape | a street with a house number (`Musterstraße 12a`, `Am Example 12-14`, `Berliner Straße 5`), `Postfach 12 34 56`; a postcode line in the first 15 lines with the 1–3 lines above it, stopping at an empty line or the sender; elsewhere a postcode line joins the street right above it |
  | Catch-all | any remaining token holding 6+ digits that is not a date or an amount |

- **What stays readable:** the sender, dates other than birth dates, amounts, notice periods, the subject and the body.
- **Known details:** the addressee of every letter in the library; on the Mac, the Contacts "me" card (names, nickname, postal addresses) when access is already allowed (never asked for here); later, the "You" profile. The letter's sender is never hidden by the name rules.
- **The request:** Claude Sonnet 5.5, effort medium, one request, no tools, no files. The text is the user message; the fixed instructions treat it as data, ask for plain text under about 200 words, keep placeholders as written and never pay, sign or reply for the owner. If Claude declines, Anthropic may re-run the same request on another Claude model inside the same call. A cleaned text over 60,000 characters (about 30 pages) is never sent.
- **The answer:** placeholders are put back on the device in one pass; kept in memory for this app session only, never written to disk or iCloud, never logged.
- **Errors in plain words, each with one next step:** no internet (Try Again), device locked "Unlock your iPhone to use this." (on the Mac "Unlock your Mac to use this."; Try Again), key not accepted (Open Settings), credit run out (Close), busy, down or timed out (Try Again), Claude couldn't explain it (Close), too long (Close), anything else "Something went wrong. Nothing was saved." (Try Again). The server's own message is never shown or logged.
- **Tests** use a fake explainer compiled only into Dom Test (`-DomExplainFake YES`, with its own fake key on the device; `-DomExplainNoKey YES` starts without one; `-DomExplainFakeFailOnce YES` fails the first send as offline). The network is never touched in tests; the Dom app contains no fake.
- **Privacy label:** "Other User Content · App Functionality · not linked to you · no tracking" (`PrivacyInfo.xcprivacy`), true once someone turns Explain on.
- **Try Again** re-sends the exact cleaned text the owner confirmed; it never cleans again.

## Do / Don't
- Do show the cleaned text before anything is sent; nothing goes without the Send tap.
- Don't send the scan, the PDF or the second reading. Don't send in the background or for more than one letter.
- Don't log the text, names, numbers, the key or the answer.
- Don't act on the answer: no to-dos, no links, nothing tappable.
