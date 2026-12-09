# uv-debian

Independent Debian packaging for [`uv`](https://github.com/astral-sh/uv), the
Python package and project manager.

**This is the package that removes the reason the `griffo` repository existed.**
It was in this estate's sources with a comment saying it was there for the
`uv` from `astral`; it isn't any more.

Ships both commands — `uv` and `uvx`, the shim equivalent to `uv tool run` —
**built from upstream's source at a pinned commit** with a packaged Rust
toolchain, and adds:

- a build through **`cargo auditable`** for both, which writes the crate list
  into each binary so the vulnerability scan has something to read — see below,
  this is why it stopped repacking upstream's binaries;
- **manual pages for both**, generated from the binaries; the `uv` page
  documents all 22 subcommands, not just the dispatcher's options;
- **completions for both** — `uvx` is not an alias and generates its own.

No patches; upstream needs none for this purpose.

## Deliberately not depending on python3

`uv` downloads and manages its own interpreters — `uv python install` is one of
the reasons to use it — and the binary is static, so it runs before any Python
exists. A dependency on the distribution's Python would misstate what this
needs.

## Why it builds from source

A prebuilt Rust binary records nothing about what went into it. Unlike Go,
Rust embeds no module list, so `trivy rootfs` over upstream's published
binaries reports `0 language-specific files` and the zero-findings rule passes
without having read anything at all.

Measured on the sibling `viu` package on 2026-12-09: the same source built
plain scans as nothing, and built through `cargo auditable` scans as a
`rustbinary` target with its full crate set. `debian/rules` fails the build if
the `.dep-v0` section is missing from **either** binary — `uvx` is small and
easy to overlook, and a shim the scan cannot read, sitting beside a `uv` it
can, would be a hole in exactly the place nobody looks.

The compiler is an `apt` package from Ubuntu's own Rust backport staging PPA,
which `roles/sources` references on the fleet as well. It has to come from
somewhere other than the series: `uv` declares `rust-version` 1.98, which
`cargo` enforces, and neither `resolute` nor `stonking` carries newer than
1.97.

Taking it from a repository the estate already trusts is what replaced the
toolchain tarball this used to fetch from `static.rust-lang.org` and check
against a sum committed here — a second, private supply chain for the one
component that compiles everything else. Which compiler is used is now
declared in `debian/control` alone, and `debian/rules` and
`debian/orig-source.sh` both read it back from there.

The costs are real. This is among the largest crate graphs here, so the build
is long; and it ships binaries built against the series' `glibc` rather than
upstream's static `musl` ones, so the package now declares library
dependencies where it correctly declared none. That does not affect running
`uv` before any Python exists, which is the point of `uv python install`.

## How the source is pinned

`debian/upstream/source-commit` holds the commit that upstream's release tag
names, and `debian/orig-source.sh` clones that tag and refuses to go on unless
`HEAD` matches, so a moved tag fails the build rather than being packaged.

This replaced a pair of checksum files, and with them a trap worth recording
even though nothing reads those sums now. Upstream publishes **both** a
per-artifact `<asset>.sha256` and a combined `sha256.sum`, and the combined one
writes entries in **binary mode** — `5597…fd2 *uv-…tar.gz`, an asterisk rather
than a second space. A `grep " <name>$"` matches nothing and `sha256sum` then
reports _"no properly formatted checksum lines found"_, which reads like a
corrupt sums file rather than a bad pattern.

Those sums covered the **binary release** in any case, so they could say
nothing about source, and upstream publishes no sum for source. A commit id is
upstream's own name for the tree. The crates need no sums recorded:
`Cargo.lock` carries one per crate, `cargo vendor --locked` refuses anything
the lock does not name, and `cargo` re-checks each vendored crate's
`.cargo-checksum.json` on every build.

## The self-test runs `uv`, not just `uv --version`

`debian/rules` creates a virtual environment during the build, which exercises
interpreter discovery and the filesystem layer. It runs with `--offline`,
`UV_NO_CONFIG=1` and an isolated `UV_CACHE_DIR`, so the build cannot depend on
the network or on the builder's real `uv` cache — the same hygiene problem the
`ruff` package hit with ambient configuration. Verified to fail when handed a
broken binary, not merely to pass when handed a good one.

## Building

```sh
./debian/orig-source.sh 0.13.13   # clone + verify + vendor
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
