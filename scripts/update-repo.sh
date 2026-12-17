#!/bin/bash
# Usage: scripts/update-repo.sh [docs-dir]
# Regenerates Packages, Packages.gz/.bz2/.xz, Release, index.html and depiction pages from
# docs/debs. Signs Release only when REPO_GPG_KEY is set (otherwise unsigned, stale signatures removed).
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOCS="${1:-$ROOT/docs}"
exec /usr/bin/python3 "$ROOT/scripts/repo_index.py" scan "$DOCS"
