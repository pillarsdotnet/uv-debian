#!/bin/bash
# Fetch the upstream tarball, verify it against upstream's published sum, and
# put it where dpkg-buildpackage expects the orig tarball.
#
# THIS IS WHERE THE AUTHORITATIVE CHECK HAPPENS, because dpkg-source unpacks
# the orig before debian/rules runs and so the build never sees the tarball.
# rules verifies the two extracted binaries separately.
#
# A TRAP WORTH RECORDING: upstream publishes BOTH a per-artifact
# "<asset>.sha256" and a combined "sha256.sum", and the combined one writes its
# entries in BINARY mode - "<hash> *<name>", with an asterisk rather than a
# second space. A grep for " <name>$" therefore matches nothing and sha256sum
# reports "no properly formatted checksum lines found", which looks like a
# corrupt sums file rather than a bad pattern. This uses the per-artifact file,
# which has no such ambiguity.
set -euo pipefail

version="${1:?usage: $0 <upstream-version>}"
here="$(cd "$(dirname "$0")" && pwd)"
target="uv-x86_64-unknown-linux-musl.tar.gz"
base="https://github.com/astral-sh/uv/releases/download/${version}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

cd "$work"
echo "fetching $target and its .sha256" >&2
curl -fsSL -o "$target" "${base}/${target}"
curl -fsSL -o "${target}.sha256" "${base}/${target}.sha256"

echo "verifying against upstream's published sum" >&2
sha256sum --check --strict "${target}.sha256"

cp "${target}.sha256" "$here/upstream/checksums"
cp "$target" "$here/../../uv_${version}.orig.tar.gz"
echo "wrote ../uv_${version}.orig.tar.gz" >&2

echo "NOTE: debian/upstream/binary-sha256 is NOT updated by this script." >&2
echo "After unpacking the new orig, refresh it with:" >&2
echo "  sha256sum uv uvx > debian/upstream/binary-sha256" >&2
