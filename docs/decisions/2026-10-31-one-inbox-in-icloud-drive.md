# Everything comes in through one Inbox folder in iCloud Drive

**Date:** 2026-10-31
**Who decided:** mine

## Context
Mail, photos, PDFs and emails all need to get into Dom.

## Decision
Every way in ends in `iCloud Drive/Dom/Inbox`: the scanner, Share → Dom, and Save to Files from Mail. No separate email address.

## Why
Forwarding an email to an alias of my own inbox adds nothing; Save to Files already puts it in iCloud.

## Alternatives
An iCloud alias read by a Mail rule on the iMac: more moving parts, same result.

## What it means
Whatever lands in Inbox is picked up, however it got there.
