#!/bin/sh
# Grep guards for rules the compiler can't check. Run from anywhere; exits 1 and lists the lines on a hit.
#   1. Files are moved, replaced or deleted only in the allowlisted files (everything else goes through Coordinated).
#   2. A log call never interpolates a file name, text, amount, IBAN, number, path, payment detail, addressee, key or answer (log short IDs,
#      counts and enums only).
#   3. The sorting layer never reads the clock itself; `now` comes in as an injected default.
#   4. Network calls only in the allowlisted files; the Claude address and key header only in the Claude client and the
#      online readers, the Mistral address only in the online readers.
# Tests and DomUITests are not scanned. Add to an allowlist only with a reason next to it.
cd "$(dirname "$0")/.." || exit 1
failed=0

swift_sources() {
    grep -rnE --include='*.swift' "$1" Apps Packages/DomCore/Sources 2>/dev/null
}

report() {
    if [ -n "$2" ]; then
        echo "guard failed: $1"
        echo "$2" | sed 's/^/  /'
        failed=1
    fi
}

# 1. Destructive file calls. Allowed: the coordinated file layer, scratch and temp folders, Dom's own copies
# (read-only copy, sample letters, model download), the share queue's own entries.
allowed='^(Packages/DomCore/Sources/DomCore/(Coordinated|InboxWriter|ReadOnlyCopy)\.swift|Packages/DomCore/Sources/DomSorting/(ModelFiles|Sorter)\.swift|Apps/Shared/ShareQueue\.swift|Apps/DomShare/ShareModel\.swift|Apps/Dom/Onboarding/SampleLetters\.swift):'
hits=$(swift_sources '\.(moveItem|removeItem|replaceItemAt|trashItem)\(' | grep -Ev "$allowed")
report "moveItem/removeItem/replaceItemAt/trashItem outside the allowlist in scripts/guards.sh" "$hits"

# 2. Sensitive values in a log call (single-line calls only).
hits=$(swift_sources '(log|logger|Logger)[A-Za-z]*(\.[a-z]+)?\(.*\\\(' \
    | grep -E '\\\([^)]*\b(fileName|originalFileName|text|amount|iban|number|shown|url\.path|path|second|reference|recipient|bic|total|payBy|addressee|names|key|apiKey|cleaned|answer)\b')
report "a log call interpolates a file name, text, amount, IBAN, number, path, payment detail, addressee, key or answer" "$hits"

# 3. The clock in the sorting layer: only as an injected default, `now: ... = { Date() }`.
hits=$(grep -rnE --include='*.swift' 'Date\(\)|Date\.now|[^A-Za-z0-9_]\.now\b' Packages/DomCore/Sources/DomSorting \
    | grep -Ev '@escaping.*=[[:space:]]*\{[[:space:]]*(Date\(\)|\.now)[[:space:]]*\}')
report "Date() or .now in DomSorting outside an injected default" "$hits"

# 4. Network calls. Allowed: Ollama on this Mac, the built-in model's download (model files come down, nothing is sent),
# the Claude client, which sends only a cleaned letter the owner confirmed, and the online readers, which send a letter's
# saved text only for allowed folders, only with the owner's own key.
allowed='^(Packages/DomCore/Sources/DomSorting/(OllamaClient|ModelFiles|OnlineReader)\.swift|Apps/Dom/Explain/ClaudeClient\.swift):'
hits=$(swift_sources '\b(URLSession|URLRequest|NWConnection)\b' | grep -Ev "$allowed")
report "URLSession/URLRequest/NWConnection outside the allowlist in scripts/guards.sh" "$hits"
hits=$(swift_sources 'api\.anthropic\.com|x-api-key' \
    | grep -Ev '^(Apps/Dom/Explain/ClaudeClient|Packages/DomCore/Sources/DomSorting/OnlineReader)\.swift:')
report "api.anthropic.com or x-api-key outside ClaudeClient.swift and OnlineReader.swift" "$hits"
hits=$(swift_sources 'api\.mistral\.ai' | grep -Ev '^Packages/DomCore/Sources/DomSorting/OnlineReader\.swift:')
report "api.mistral.ai outside Packages/DomCore/Sources/DomSorting/OnlineReader.swift" "$hits"

[ "$failed" -eq 0 ] && echo "guards passed"
exit "$failed"
