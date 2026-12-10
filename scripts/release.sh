#!/bin/sh
# Usage: scripts/release.sh 1.0.1
# Bumps the version (windows/Cargo.toml is the single source; the Mac build reads it),
# commits, tags v<version> and pushes. GitHub Actions then builds both apps and
# publishes the release that "Check update" installs from.
# Add a "## <version>" section to docs/CHANGELOG.md first — it becomes the release notes.
set -e
V="$1"
[ -n "$V" ] || { echo "usage: $0 <version>"; exit 2; }
cd "$(dirname "$0")/.."
if [ -n "$(git status --porcelain -- . ':!docs/CHANGELOG.md')" ]; then echo "Commit your changes first (only docs/CHANGELOG.md may be uncommitted)."; exit 1; fi
grep -q "^## $V" docs/CHANGELOG.md || { echo "Add a '## $V' section to docs/CHANGELOG.md first."; exit 1; }
sed -i '' "s/^version = \".*\"/version = \"$V\"/" windows/Cargo.toml
(cd windows && cargo metadata --format-version 1 >/dev/null)
git add windows/Cargo.toml windows/Cargo.lock docs/CHANGELOG.md
git commit -m "Release $V"
git tag "v$V"
git push origin main "v$V"
echo "Pushed v$V — watch: gh run watch \$(gh run list --workflow release --limit 1 --json databaseId -q '.[0].databaseId')"
