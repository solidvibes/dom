# The MacBook does the reading

**Date:** 2026-11-01
**Who decided:** mine
**Supersedes:** docs/decisions/2026-10-31-mac-does-the-reading.md, docs/decisions/2026-10-31-devices-iphone-and-mac.md

## Context
There is no iMac. The only Mac is my MacBook (M3 Pro).

## Decision
Dom runs on iPhone and Mac. The sorter runs on my MacBook: it reads the text with Apple's text recognition and asks a local model (Ollama, chosen in settings) what each document is and what I have to do. A Mac mini can take over later.

## Why
It's the Mac I have. No document leaves my devices, and the MacBook is stronger than the phone.

## What it means
The sorter is not always on. Letters scanned while the MacBook is closed or asleep wait in Inbox and are read when it is open again. Only one Mac sorts; moving to a Mac mini later means installing the sorter there and not opening it at login on the MacBook.
