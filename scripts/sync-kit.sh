#!/bin/sh
# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
#
# Refresh the plugin kit, src/pluginkit.j and src/pluginwork.j, from a Grimoire
# release: the newest tag of the checkout at ../../apps/grimoire (or GRIMOIRE_SRC), or
# the tag GRIMOIRE_REF names. A release, not main, so the copy never needs an
# unreleased interpreter. The copies are never edited here; a change belongs in
# Grimoire first.

set -eu

cd "$(dirname "$0")/.."
sibling=${GRIMOIRE_SRC:-../../apps/grimoire}
if ! git -C "$sibling" rev-parse --git-dir >/dev/null 2>&1; then
    echo "no Grimoire checkout at $sibling (set GRIMOIRE_SRC)" >&2
    exit 1
fi
ref=${GRIMOIRE_REF:-$(git -C "$sibling" tag --sort=-v:refname | head -n 1)}
if [ -z "$ref" ]; then
    echo "the checkout at $sibling has no release tag (set GRIMOIRE_REF)" >&2
    exit 1
fi
for f in pluginkit.j pluginwork.j; do
    tmp=$(mktemp)
    if ! git -C "$sibling" show "$ref:src/$f" >"$tmp" 2>/dev/null; then
        rm -f "$tmp"
        echo "Grimoire $ref has no src/$f" >&2
        exit 1
    fi
    if cmp -s "$tmp" "src/$f"; then
        rm -f "$tmp"
        echo "src/$f is current with Grimoire $ref"
    else
        mv "$tmp" "src/$f"
        echo "src/$f refreshed from Grimoire $ref"
    fi
done

# The kit's floor is the plugin's floor too: say when deck.toml falls behind it.
kit=$(sed -n 's/^# pragma-jennifer-version: *//p' src/pluginkit.j)
deck=$(sed -n 's/^jennifer = "\(.*\)"$/\1/p' deck.toml)
if [ "$kit" != "$deck" ]; then
    echo "note: the kit needs jennifer $kit, deck.toml says $deck" >&2
fi
