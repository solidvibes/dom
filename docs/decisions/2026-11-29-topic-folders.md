# Folders by topic, senders as labels, a fixed payment mark

**Date:** 2026-11-29
**Who decided:** mine
**Amends:** docs/decisions/2026-11-29-subfolders-and-labels.md

## Context
My car insurance letters landed in four folders, one per sender (advisor, casco insurer, another insurer from an incident), because the AI names a new subfolder after the company. A payment letter also wasn't labelled as one: "payment" competed with sender and topic for the 3 label spots.

## Decision
- **Subfolders are topics, not senders**, everywhere: car insurance goes to `Car › Insurance`, whoever sent it. The sender becomes a label.
- **Topics come from a starter list per area** that grows. The AI picks from it and may suggest a new topic only when none fits, never a company name; I confirm it once and it joins the list. Starter list: Car: Insurance, Repairs & Service, Tax & Fees, Purchase & Leasing, Fines · Apartment: Rent, Energy, Internet & Phone, Insurance, Building · Health: Insurance, Bills, Results & Prescriptions · Bank & Tax: Bank, Tax, Pension, Insurance · Work: see below · Other: none.
- **Work is grouped by employer, then topic**: `Work › Norvik GmbH › Payroll` (topics: Payroll, Contract, Expenses, Certificates). A new employer is the only new non-topic folder the AI may suggest. No year folders: file names start with the date.
- **Payment is a fixed mark**, separate from the 3 labels: To pay, Paid or none, set by the AI on every letter and switchable with a tap. To pay always comes with a to-do.
- **File all as suggested may make a folder for a topic already on the list**, never for a new topic or employer (amends "File all never makes a folder").
- **Old folders get a suggested tidy-up**: per old sender folder, Dom suggests "Move N letters from Car › Kestrel to Car › Insurance" and labels them with the old folder's name. Nothing moves without my tap; a move never replaces a file; the empty folder stays.

## Why
"They should all ideally land at the same place." A fixed list keeps a small model from making near-duplicates ("Insurance", "Car insurance"). A three-way mark is more reliable than a free label. Jobs change, so Work is the one place where the company is the folder.

## Alternatives
The AI naming topics freely (near-duplicates). A "Payment" label (missed when 3 spots are full). Work by payroll then employer, or year then employer (a job split across folders, or a fourth level). Dom learning from my moves, typing my own labels and moving several letters by hand: later.

## What it means
The sorter, the iPhone app and the Mac app change together again. Existing sender folders stay until I approve the tidy-up. Built before the folder home pages plan, which then builds on topic folders.
