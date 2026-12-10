# Experimental frame-to-detector probe

The unchanged algorithm initializer succeeded in run 48619137579. This next
source-only experiment connects the existing owned NV21 frame normalizer to an
actual `sec_face_detect` call on a disposable Linux runner. It is prepared without
dispatching another workflow. A separate explicit approval is required to run it.

Two uniform synthetic YUV frames (160 by 120, Y=16 or 128, U=V=128) run in separate
emulated processes with fresh initialization and cleanup. No photograph, camera,
credential, enrollment or real template is used. A zero-filled disposable database
placeholder satisfies the observed non-null/count argument; it is neither enrolled
nor passed to recognition, persisted or exported. No parameter or threshold is
changed. This probe never calls extraction, registration, liveness or verification.

The detector call positions are inferred from the retained immutable machine code,
including the overwritten x1 argument, mode 1, count 1, 96-byte result, 0x18000-byte
scratch and 16-byte diagnostic descriptor with 512-byte diagnostic storage. This
is an experimental invocation, not a supported proprietary API header. Complete
transitive workspace bounds remain unproved. Guard pages, canary padding, read-only
pixel storage, a process alarm and a parent timeout bound the experiment; they do
not prove that the engine is memory safe.

The source input reuses the already tested immutable downloader and glibc shims.
Its full size, SHA-256, Git blob and ELF checks run before loading, and SHA-256 is
checked again afterward. Large input remains on the runner. Only a small JSON
report is uploaded, including failures and raw detector returns. A nonzero
rectangle in a uniform frame requires inspection and fails this conservative
probe; it is not independently a successful match or a measured false acceptance.

An arbitrary detector return is kept as raw evidence. It is not interpreted using
the unrelated verification-status enum. Completing both flat-frame calls with
intact canaries and zero rectangles establishes only this narrow experiment.
Matching, spoof resistance, legitimate enrollment, Android camera/service and
installation readiness all remain false or unverified.

Local compilation and `--self-test` run only our own normalizer and guarded
allocations with synthetic bytes. The compiled probe rejects donor execution on
Android; the Python runner rejects non-Linux or non-x86_64 hosts before downloading.
No installer, VINTF/init modification or phone execution is included.
