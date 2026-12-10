# Samsung Face 2.0 donor staging

This prepares a separate runner directory containing the real donor service,
unchanged init file, libraries, firmware inputs and a proposed Face 1.0/Samsung
Face 2.0 VINTF fragment. It does not install the bundle into a ROM or connect the
CPU policy, enrollment guard or frame component to Android.

The source is `BasGame1/vendor_samsung_gta8wifi` at immutable commit
`692729b71beb5868fa6c54f6dba9314c103dc39e`. The ten selected source paths, sizes
and Git blob IDs were checked against its complete 602-entry tree
`84e18292125e9ae85cefdf7882c1c6f8ef8f8069`. The inputs total 47,290,658 bytes.
Full donor downloads are restricted to an ordinary Linux GitHub Actions runner.
Only the 334-byte init file was fetched locally during source preparation.

The `Face 2.0 donor staging (no installation)` workflow runs synthetic packager
tests. Its optional `stage_donor` input defaults to false. If enabled in a future
authorized run, it streams each pinned file into a temporary directory, checks
its exact size and Git blob hash, records SHA-256, and checks AArch64 ELF headers
and static `DT_NEEDED` entries. No donor executable or library is loaded. The
final staging directory appears only after every input and metadata check passes;
an existing output is refused. Executables get mode 0755; other files get 0644.
The donor service name and init bytes are preserved.

The only accepted full-download output is
`$GITHUB_WORKSPACE/work/face20-donor`. It is separate from mounted partitions and
build outputs. The workflow uploads only `package-report.json`; donor binaries
and firmware stay on the runner. The existing ColorOS build workflow and
`scripts/build.sh` are unchanged. Publication does not dispatch either workflow.

The donor's `libFaceAuth` uses TEEC. The proposed VINTF fragment and library
inventory do not establish working TEE access, a trusted application, linker
symbols or namespaces, SELinux labels or permissions, camera compatibility,
enrollment authorization, liveness, genuine matching or per-user storage on
vayu. `externalNeededLibraries` lists dependencies not supplied by this bundle;
even an empty list would not establish compatibility. The report therefore keeps
installation and runtime readiness false. No authentication success is fabricated.

Run the tests locally from the repository root using synthetic fixtures only:

```sh
python3 -m unittest discover -s scripts/face -p 'test_package_face20_donor.py' -v
```

These tests validate staging behavior, not Android Face Unlock. This source patch
contains no installer, image modification, SELinux change, phone execution or
biometric input.
