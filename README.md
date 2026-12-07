# uv-debian

Independent Debian packaging for [`uv`](https://github.com/astral-sh/uv), the
Python package and project manager.

**This is the package that removes the reason the `griffo` repository existed.**
It was in this estate's sources with a comment saying it was there for the
`uv` from `astral`; it isn't any more.

Ships both binaries upstream publishes — `uv` (44.8 MB) and `uvx` (420 KB, the
shim equivalent to `uv tool run`) — and adds:

- **upstream's published sha256 verified**, at fetch time and again at build;
- **manual pages for both**, generated from the binaries; the `uv` page
  documents all 22 subcommands, not just the dispatcher's options;
- **completions for both** — `uvx` is not an alias and generates its own;
- **no library dependencies**, correctly, because there are none.

No patches; upstream needs none for this purpose.

## Deliberately not depending on python3

`uv` downloads and manages its own interpreters — `uv python install` is one of
the reasons to use it — and the binary is static, so it runs before any Python
exists. A dependency on the distribution's Python would misstate what this
needs.

## A checksum trap worth knowing

Upstream publishes **both** a per-artifact `<asset>.sha256` and a combined
`sha256.sum`, and the combined one writes entries in **binary mode**:

```text
5597…fd2 *uv-x86_64-unknown-linux-musl.tar.gz
```

An asterisk, not a second space. So a `grep " <name>$"` matches nothing and
`sha256sum` then reports _"no properly formatted checksum lines found"_ — which
reads like a corrupt sums file rather than a bad pattern. `orig-source.sh` uses
the per-artifact file, which has no such ambiguity.

This is the third distinct checksum shape across this estate's packaging:
the `zellij` sum covers the _binary inside_ the archive, the `ruff` and `uv` sums
cover the _archive_, and `viu` and `jujutsu` publish none at all. Check which one an upstream
means; don't assume.

## The self-test runs `uv`, not just `uv --version`

`debian/rules` creates a virtual environment during the build, which exercises
interpreter discovery and the filesystem layer. It runs with `--offline`,
`UV_NO_CONFIG=1` and an isolated `UV_CACHE_DIR`, so the build cannot depend on
the network or on the builder's real `uv` cache — the same hygiene problem the
`ruff` package hit with ambient configuration. Verified to fail when handed a
broken binary, not merely to pass when handed a good one.

## Building

```sh
./debian/orig-source.sh 0.13.10   # fetch + verify, write ../uv_0.13.10.orig.tar.gz
sha256sum uv uvx > debian/upstream/binary-sha256   # after unpacking
dpkg-buildpackage -us -uc -b
```

## Tracking upstream

`uscan --report` notices new versions. **`uv` releases several times a month**, so
this will need attention more often than most — the same caveat as `ruff`.

## One waived finding

`.trivyignore` waives one finding in the scan that gates publishing: the
`rsa` crate's timing side channel, CVE-2023-49092, reached only through the
`reqsign` crates that `uv` uses to authenticate to cloud-storage indexes. The
fix is in `rsa` 0.10.0, which those crates have not moved to, so it cannot be
taken here without patching them. The waiver expires on 2027-03-07, when
the scan reports the finding again unless it is renewed on purpose.
