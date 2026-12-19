# Choose your AI: Dom's own AI by default, Ollama optional, Mistral and Claude with your own key, on the Mac and the iPhone

**Date:** 2026-12-16
**Who decided:** mine (page "Choose your AI and folder rules", items 1–7 and 9 as recommended); agent's (the details marked so)
**Amends:** `2026-12-08-sorting-quality.md` (Gemma through Ollama as the suggested reader), `2026-12-08-cloud-reading.md` ("Claude stays for Explain"; online reading now on the Mac too), `2026-12-07-iphone-reads-on-its-own.md` (built now)

## Context
Reading needed Ollama installed and running, the Model menu showed only what could read right now, and the iPhone did not read at all. The owner wants to stop using Ollama and to choose the AI in Settings.

## Decision
1. **First open asks how Dom should read**: Dom's own AI on this Mac (first, selected), Apple's AI (no download), online with your own key (Mistral or Claude), and Ollama only when Dom finds it running. The download starts only after Continue.
2. **Ollama stays an option**, never the default.
3. **Dom's own AI is Gemma 4**, run by Dom with MLX, downloaded once into its own container. A Mac with 8 GB of memory or less gets Qwen3 4B instead (agent's).
4. **Apple's AI reads while Dom's own AI downloads**, so nothing waits; Dom switches over by itself when the download finishes (assumed by the agent, owner ok).
5. **Claude may read letters, not only explain them**, with the same key as Explain. Mistral is listed first.
6. **One AI choice for the household**, synced through iCloud. An online AI or Apple's AI means the iPhone reads a letter right after it is scanned; Dom's own AI or Ollama means the Mac reads it. A letter is read once: the first device to start marks it and the other skips it.
7. **Online AIs may read every folder except Health and Me papers** at first; the person changes the list. Letters outside it are read on the device or the Mac.
8. **Settings › Reading lists every AI, always**, each with what it needs (Ready, Download, Add key, Found).
9. **Learning a rule from each online answer** (8 Dec) waits for a later round (agent's).

## Why
Most people have no Ollama; a choice on first open makes Dom read from day one, and the iPhone reading on its own is what makes Dom work without a Mac.

## What leaves
Unchanged from 8 Dec: only the letter's text, names kept, to the provider of the person's key; never the scan or PDF. Keys live in the iCloud Keychain. Removing a key switches online reading off. Hiding personal details before online reading is a later idea.

## Alternatives
Qwen3 4B as the default (smaller, weaker). Apple's AI only (instant, weakest, untested on German letters). Each device its own choice (more to explain, two readers fighting over one letter).
