# Runner-only CPU initialization probe

This experiment asks whether the already audited complete r5q algorithm can
initialize under AArch64 emulation without a Samsung trustlet. It calls only
the statically inspected, no-argument `sec_face_create`/`sec_face_destroy` pair.
It does not call the unverified detector, enrollment or verification API.

The complete immutable 9 MB input is downloaded, Git-blob/SHA-256 verified and
kept on the runner. Never substitute a sparse inspection reference. Original
algorithm bytes stay unchanged and are rehashed after the experiment.

The runner supplies glibc forwarding shims for the audited standard imports.
All math, allocation, memory and sorting operations forward to real glibc
functions with explicit symbol versions. Android logging is discarded. No
recognition, liveness, comparison, enrollment or authorization function is
replaced. This environment differs from Android Bionic and therefore cannot
establish Android ABI compatibility, recognition accuracy or installation
readiness. Initialization success is not a successful face match.

The manual workflow retains only the small JSON report, including failures.
It contains no face images, generated templates, firmware or native libraries.
The probe runner refuses direct execution on the phone.

Run [48503778727](https://github.com/lyanteo/vayu-coloros-port/actions/runs/48503778727)
stopped during source download with an unauthenticated GitHub API rate limit.
The library was never loaded and no initializer call was attempted. This result
does not establish whether the CPU engine can initialize.

Source retrieval now uses a public raw URL pinned to donor commit
`ad0c8b31e6fc99b8dca7d42b3e0c5b5d1c34acf1`. GitHub metadata confirmed that its
exact path still names the same audited Git blob and size. A 64-byte HTTP 206
header read matched the previous evidence; the complete source was not downloaded
locally. The runner still requires the full size, SHA-256, Git blob SHA-1 and
AArch64 ELF type before use. It accepts only a complete HTTP 200 response for
execution input and sends no credential. Reports distinguish download/build
failures from attempted native execution. The transport fix has no new run;
the original workflow was not dispatched again.
