# The Mac reads documents with a local AI

**Date:** 2026-10-31
**Replaced by:** 2026-11-01-macbook-does-the-reading.md
**Who decided:** mine

## Decision
The sorter runs on the iMac, which is always on. It reads the text with Apple's text recognition and asks a local model (Ollama, model chosen in settings; Apple's on-device model as an option) what each document is and what I have to do. The iPhone captures and shows.

## Why
No document leaves my devices. The iMac is always on and stronger than the phone.

## What it means
Scans made while the iMac sleeps get read when it wakes. The model is a setting, not a choice baked into the code.
