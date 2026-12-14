#!/bin/sh
# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
#
# Formatting, lint and the unit tests: what CI runs.
#
# The tests run from the repository root, because they reach the fake renderer
# at tests/fake-renderer. `JENNIFER` picks the interpreter.

set -eu

cd "$(dirname "$0")/.."
JENNIFER=${JENNIFER:-jennifer}

# src/pluginkit.j and src/pluginwork.j are copies of the kit of a Grimoire
# release. When a Grimoire checkout is at ../../apps/grimoire (or GRIMOIRE_SRC), say
# if they have fallen behind its newest tag (or GRIMOIRE_REF);
# scripts/sync-kit.sh refreshes them. A warning, not a failure: CI has no
# checkout.
sibling=${GRIMOIRE_SRC:-../../apps/grimoire}
if git -C "$sibling" rev-parse --git-dir >/dev/null 2>&1; then
    ref=${GRIMOIRE_REF:-$(git -C "$sibling" tag --sort=-v:refname | head -n 1)}
    for f in pluginkit.j pluginwork.j; do
        if [ -n "$ref" ] && ! git -C "$sibling" show "$ref:src/$f" 2>/dev/null | cmp -s - "src/$f"; then
            echo "note: src/$f differs from Grimoire $ref (scripts/sync-kit.sh)" >&2
        fi
    done
fi
SOURCES="src/mermaid.j src/mermaid_test.j bin/grimoire-mermaid"

unformatted=$("$JENNIFER" fmt -l $SOURCES)
if [ -n "$unformatted" ]; then
    printf 'not formatted (run `jennifer fmt -w`):\n%s\n' "$unformatted" >&2
    exit 1
fi
echo "ok  format"

# lint exits 0 even with findings, so the findings themselves are the gate:
# warnings and errors. Info findings (a deprecation notice, L301) are advice
# and do not fail it.
findings=$("$JENNIFER" lint $SOURCES 2>&1)
if printf '%s\n' "$findings" | grep -qE ': (warning|error):'; then
    printf '%s\n' "$findings" >&2
    exit 1
fi
echo "ok  lint"

out=$("$JENNIFER" test src/mermaid_test.j 2>&1) || true
summary=$(printf '%s\n' "$out" | grep -E '^[0-9]+ passed' || true)
case "$summary" in
    *" 0 failed"*) echo "ok  tests: $summary" ;;
    *) printf '%s\n' "$out" | grep -v '^PASS' >&2; exit 1 ;;
esac
