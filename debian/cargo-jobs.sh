#!/bin/sh
# Print how many compiler jobs this build may run at once.
#
# Usage: cargo-jobs.sh [GiB-per-job]        (default 1)
#
# cargo runs one rustc per visible CPU, which is the wrong rule wherever
# memory rather than the core count is the binding constraint. A CI job
# container in this estate is given --memory=4g and sees every core of the
# builder - roles/forgejo builds the option string from
# forgejo_runner_container_memory and passes no --cpus - so the default starts
# one rustc per core of a 16-core host inside a 4 GiB cgroup and the kernel
# kills them. The build fails as "rustc was terminated by a deadly signal",
# which names neither memory nor parallelism and sends you looking elsewhere.
#
# THE ANSWER IS THE SMALLER OF WHAT WAS ASKED FOR AND WHAT FITS, which is the
# whole point and was got wrong once. An earlier version let
# DEB_BUILD_OPTIONS=parallel=N override the memory figure outright, on the
# reasoning that policy requires honouring it. Policy requires the opposite
# reading: a package must not use MORE than parallel=N, and using fewer is
# always allowed. Overriding also made the cap useless in practice, because
# dpkg-buildpackage SETS parallel=N ITSELF from nproc - measured, it exports
# parallel=16 inside this 4 GiB container - so the cap handed back exactly
# the number it existed to replace and the build died as before.
#
# What fits is GiB-per-job of the cgroup's limit, bounded below by one job.
# The figure is derived rather than hardcoded so it is right wherever the
# build runs: measured on this host, the limit reads 4 GiB in a CI container
# and "max" outside one, where the core count stands unchanged - so an
# unconstrained machine gives up nothing by capping.
#
# GiB-PER-JOB IS EMPIRICAL AND PER-PACKAGE. rustc's peak is per-crate, and a
# crate compiled with "-C codegen-units=1 -C opt-level=3" under fat LTO, as
# this workspace's release profile does, holds the whole crate in memory at
# once. If a build is still killed, raise the ratio rather than the limit:
# spending the host's RAM to paper over a build that can simply be told how
# much parallelism it may have is the wrong trade, and it leaves every other
# builder broken.
set -eu

per_job_gib="${1:-1}"

limit_file=/sys/fs/cgroup/memory.max

cpus="$(nproc)"

# What the build system asked for, which policy makes a ceiling and not a
# target. Absent - someone ran debian/rules by hand - the core count stands in.
requested="$(
    for opt in ${DEB_BUILD_OPTIONS:-}; do
        case "$opt" in
            parallel=*) echo "${opt#parallel=}"; exit 0 ;;
        esac
    done
    echo "$cpus"
)"

case "$requested" in
    '' | *[!0-9]*) requested="$cpus" ;;
esac

# What the memory limit allows. No readable cgroup v2 limit, or no limit set,
# means memory is not the binding constraint and the request stands.
fits="$requested"

if [ -r "$limit_file" ]; then
    limit="$(cat "$limit_file")"
    case "$limit" in
        '' | max | *[!0-9]*) ;;
        *) fits=$(( limit / 1073741824 / per_job_gib )) ;;
    esac
fi

if [ "$fits" -lt 1 ]; then
    fits=1
fi

if [ "$fits" -lt "$requested" ]; then
    echo "$fits"
else
    echo "$requested"
fi
