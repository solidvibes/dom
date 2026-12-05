#!/bin/sh
# Grep guards for rules the compiler can't check. Run from anywhere; exits 1 and lists the lines on a hit.
#   1. Files are moved, replaced or deleted only in the allowlisted files (everything else goes through Coordinated).
#   2. A log call never interpolates a file name, text, amount, IBAN, number, path, payment detail or addressee (log short IDs, counts and enums only).
#   3. The sorting layer never reads the clock itself; `now` comes in as an injected default.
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
    | grep -E '\\\([^)]*\b(fileName|originalFileName|text|amount|iban|number|shown|url\.path|path|second|reference|recipient|bic|total|payBy|addressee|names)\b')
report "a log call interpolates a file name, text, amount, IBAN, number, path, payment detail or addressee" "$hits"

# 3. The clock in the sorting layer: only as an injected default, `now: ... = { Date() }`.
hits=$(grep -rnE --include='*.swift' 'Date\(\)|Date\.now|[^A-Za-z0-9_]\.now\b' Packages/DomCore/Sources/DomSorting \
    | grep -Ev '@escaping.*=[[:space:]]*\{[[:space:]]*(Date\(\)|\.now)[[:space:]]*\}')
report "Date() or .now in DomSorting outside an injected default" "$hits"

[ "$failed" -eq 0 ] && echo "guards passed"
exit "$failed"
