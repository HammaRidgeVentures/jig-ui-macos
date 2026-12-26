#!/usr/bin/env bash
# release.sh — publish the version in VERSION: a tag, a GitHub release with the source as a file, and the
# Homebrew formula, here and in the tap. Commit and push main first.
#
#   bash scripts/release.sh             TAP is the tap's checkout: ~/repos/homebrew-tap when it is not set.
#
# Homebrew downloads the file on the release, and GitHub counts those downloads:
#   gh release list; gh api repos/HammaRidgeVentures/jig-ui-macos/releases --jq '.[].assets[] | [.name, .download_count]'
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

tap=${TAP:-$HOME/repos/homebrew-tap}
version=$(cat VERSION)
tag=v$version
name=jig-screen-$version
repo=HammaRidgeVentures/jig-ui-macos

[ -z "$(git status --porcelain)" ] || { echo "Commit your changes first." >&2; exit 1; }
git fetch -q origin main
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "Push main first." >&2; exit 1; }
[ -z "$(git -C "$tap" status --porcelain)" ] || { echo "The tap has changes that are not committed: $tap" >&2; exit 1; }
if gh release view "$tag" -R "$repo" >/dev/null 2>&1; then echo "$tag is out already. Raise VERSION." >&2; exit 1; fi

mkdir -p build
git archive --format=tar.gz --prefix="$name/" -o "build/$name.tar.gz" HEAD
gh release create "$tag" "build/$name.tar.gz" -R "$repo" --target "$(git rev-parse HEAD)" \
  --title "Jig Screen $version" --notes "$(git log -1 --format=%b | sed '/^Co-Authored-By:/d')"

# The checksum of what Homebrew will download, not of the file here.
url=https://github.com/$repo/releases/download/$tag/$name.tar.gz
sum=$(curl -fsSL --retry 5 "$url" | shasum -a 256 | cut -d' ' -f1)
[ "$sum" = "$(shasum -a 256 <"build/$name.tar.gz" | cut -d' ' -f1)" ] || { echo "The download differs from the file: $url" >&2; exit 1; }

sed -i '' -e "s|^  url \".*\"|  url \"$url\"|" -e "s|^  sha256 \".*\"|  sha256 \"$sum\"|" packaging/jig-screen.rb
git -C "$tap" pull -q --ff-only
# The tap has the formula with no notes on top.
sed '/^class /,$!d' packaging/jig-screen.rb >"$tap/Formula/jig-screen.rb"
git commit -qm "The formula for $tag" packaging/jig-screen.rb && git push -q origin HEAD:main
git -C "$tap" commit -qm "jig-screen $version" Formula/jig-screen.rb && git -C "$tap" push -q
echo "released $tag"
