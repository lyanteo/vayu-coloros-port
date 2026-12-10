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
