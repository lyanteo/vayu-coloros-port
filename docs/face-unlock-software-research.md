# Samsung Face repair: offline software path research

The current port still has no working Face HAL. The research includes a bounded
ELF reader, a tested input-normalization component and the observed engine contract.
Installation and runtime readiness remain false.

The source changes belong only to `lyanteo/vayu-coloros-port`. The investigation
does not modify the running phone, its security policy or its biometric data.

## Findings

The SM-G990B donor uses QSEE trustlet `sec_fr`; its public certificate chain
names Samsung SM8350. The phone reports SM8150 / msmnile. These are different
platform/signing inputs. Certificate names do not prove the phone's actual TEE
trust policy or a runtime rejection.

The older public r5q engine's `sec_fr_engine_IsTZSuppor` returns zero, but the
real service still reaches QSEE. `FaceService::engineInit` calls the engine at
0x20e30. Fresh initialization loads `sec_fr`. Opening a session sends command
14 at 0x5b7c. The frame branch labelled CPU sends command 7 through
`QSEECom_send_modified_cmd_64` at 0x8e90. Final authentication sends command 8 at
0x95f8 and copies response token/result fields. The non-TZ label does not make
this stack independent of the Samsung trustlet.

The gta8wifi Face 2.0 alternative uses `libFaceAuth`, ArcSoft and TEEC. Its
constructor, enrollment and authenticate handler call TEEC. The inspected m31
engine also uses TEEC. Neither provides a ready substitute for the current
service.

There is a separate r5q software algorithm, `libsecFR.so`. Runner audit
[48481208803](https://github.com/lyanteo/vayu-coloros-port/actions/runs/48481208803)
verified immutable Git blob `692b2161b469c5f55d5c050c6c6a6d745de1663f` from
`AndroidBlobs/vendor_samsung_r5q`. Its 9,054,688-byte contents have SHA-256
`6a1a7ead4c38544ba7fd9c9043e6189f149fea472ee07a367e6405e297e5796c`.
This is public mirror provenance, not independent official firmware validation.

The algorithm exports local creation, detection, liveness, feature extraction,
registration and verification functions. Its 20 dynamic imports are libc,
math and logging functions. It has no dynamic TEE or dlopen import. The
verification function reaches actual `CompareEnrollDB_Verify` implementations.
All 20 imports have matching names in the phone's direct required libraries;
that check does not prove loader namespace, symbol version or runtime ABI
compatibility.

## API constraints established by selected function bytes

Only 99,790 bytes were transferred to inspect ten function bodies and their
ELF metadata. The full algorithm remains on the runner. Selected byte ranges
and their hashes are local evidence; the locally synthesized sparse reference
is incomplete and must never be executed or installed.

`sec_face_create` initializes detector, feature extraction, liveness and the
enrollment database. It also sets built-in thresholds. These should be traced
and preserved when establishing the algorithm contract.

`sec_face_detect` clears 0x18000 bytes of caller scratch storage. The image
descriptor has dimension, stride, rotation and format fields; dimensions below
64 and unsupported rotation/format values have rejection paths. The complete
types and enumeration values remain unresolved.

`sec_face_extractFeature` has state-dependent liveness and extraction calls.
`sec_face_getOutTemplate` copies 0x3000 bytes, but registration also indexes
template slots with stride 0x5a900. The 0x3000 staging output must not be treated
as a complete enrollment database entry.

`sec_face_verify` returns several states. Its incompatible-template branch
returns 100; that is not a match. Comparison produces a candidate index, which
is zero-based and cannot be returned directly as a framework face identifier.
The complete result and liveness contract must be established before an
adapter is implemented.

## Reproducing bounded inspection

Use the small `face-software-donors.json` report from the audit artifact. The
reader requires immutable blob addressing, rejects ignored or malformed HTTP
ranges before reading their bodies, checks overlapping bytes and enforces a
256 KiB total transfer budget. It records local incompleteness explicitly.

```sh
python3 scripts/face-hal/fetch_elf_fragments.py \
  --audit face-software-donors.json --input-id r5q-algorithm \
  --output selected-native-evidence \
  --symbol sec_face_create --symbol sec_face_detect \
  --symbol sec_face_extractFeature --symbol sec_face_liveness \
  --symbol sec_face_register --symbol sec_face_verify \
  --symbol sec_face_getOutTemplate
```

Disassemble only the selected address ranges listed in the generated manifest.
Other sparse-file offsets contain placeholders, not source bytes. The full
source digest was verified on the runner; the complete library is not
independently rehashed on the phone.

## Current framework route without an authentication token

Read-only disassembly of the running phone's `services.jar` establishes a more
specific integration route. `HidlToAidlCallbackConverter.onAuthenticated`
requires a positive face ID for success and forwards a token vector with at
most one byte as a null HAT. `AidlResponseHandler` converts null to an empty
byte vector. `AuthenticationClient` skips `addAuthToken` for that length and
can continue to the listener-success callback. This corrects the assumption
that a TEE-generated authentication HAT is mandatory for every success path.
It does not prove end-to-end keyguard behavior or permit inventing a match.

The current static manufacturing feature is `jdm`. The actual framework bytecode
derives `FEATURE_JDM_HAL` from that value. When true, service discovery selects
Samsung Face 2.0 and callback setup uses `sehSetCallback`; the other branch uses
Face 3.0 and `sehSetCallbackEx`. This is branch selection, not automatic fallback
from a missing 3.0 service. The running Java field was not queried.

Enrollment remains distinct: the actual adapter serializes a credential HAT
and passes 69 bytes to the HAL. The optional authentication-token path does not
establish how a software service should validate enrollment authorization.
The phone files and security settings were not changed.

## Frame normalization and additional API evidence

The independent C++17 component in `native/face-cpu-frame` normalizes bounded
Y/U/V views to owned NV21. Synthetic tests cover separate and shared chroma
planes, row/pixel strides, minimal final-row capacity, rotation metadata,
truncation and overflow. It passed `-Wall -Wextra -Werror` with AddressSanitizer
and UndefinedBehaviorSanitizer. No camera, driver, service or donor code was
opened or loaded. This component performs no face matching.

An additional 27,444 bytes from the same immutable source supplied seven
function bodies, dynamic relocations and selected public constants. All 22
reused byte ranges passed SHA-256 checks. The new reference remains sparse and
incomplete. It must never be loaded, executed or installed.

`sec_face_verify` uses a pointer array for candidate templates and a shared
global candidate count, supplied earlier by `sec_face_detect` through argument
register `w4`. No upper bound was observed. A matched index is zero-based; the default
zero on failure must not become a framework identity. Its observed outer return
branches include 0 for match, 1 for invalid/empty input, 10 for nonmatch, 11 for
an intermediate state, and 100 for incompatible templates or a latched block
state. These observations are partial; a generic zero result from extraction,
registration or liveness has different semantics.

`SetEnrollDB` receives `(30, 448, 4, 320, 4)` during creation. Relocations identify
the enrollment-size, feature-size and patch-count globals. Database slots use
stride `0x5a900`; the `0x3000` staging packet is a separate buffer. Registration
indexes an output lookup whose selected 13-element prefix ends at 100. Its full
table/index bounds and the enrollment-completion contract remain unverified.
The detailed static observations are in
[`face-secfr-contract-observations.json`](face-secfr-contract-observations.json).

The conversion's planar selector advances chroma rows by the full Y row stride,
which differs from tightly packed I420. Normalization avoids depending on that
path. Conversion at rotation zero also mirrors horizontally. The retained BGR
allocation is created only when null, without an observed geometry-resize path.
Camera orientation and engine-session geometry therefore need explicit handling.
Liveness uses global history and several score/edge checks; preserving validated
defaults remains necessary. No thresholds or liveness settings were changed.

## Enrollment route and standalone credential guard

Read-only selection of 22 further method bodies from the current `services.jar`
retained 120,834 bytes without copying the archive. `LockSettingsService` resolves
a cached password handle, and `SyntheticPasswordManager.verifyChallengeInternal`
passes the requested challenge to Gatekeeper. Only a successful response carries
the returned credential HAT. No credential handle, password, token or runtime
state was queried. This proves a static credential-token route, while a CPU
service still needs a trusted verifier for the submitted token.

The current Face 2.0 proxy writes the standard Face 1.0 enrollment transaction
with HAT bytes, a 75-second timeout and feature vector. Its challenge transaction
writes 600 seconds. Those timeouts are hardcoded in the optimized Java proxy;
the native interfaces retain the standard timeout parameters. The JDM
authentication branch calls the standard `authenticate` transaction, with
Samsung `sehSetCallback` used for callback registration. Detailed transaction
numbers and token byte order are in
[`face-enrollment-route-observations.json`](face-enrollment-route-observations.json).

`native/face-cpu-enrollment` now implements a standalone challenge/credential
guard. It validates the exact 69-byte mixed-endian layout, user/SID/challenge
binding, expiry and revocation. Tickets bind work to a specific instance and
generation so stale enrollment workers cannot authorize or cancel a newer
operation. Synthetic tests passed with AddressSanitizer and UBSan.

The only supplied production verifier always returns unavailable, so real
enrollment remains denied. The accepting verifier is confined to unit tests.
Token parsing is not MAC verification. The inspected public Keystore
authorization interface has no generic `verifyAuthToken` method; `addAuthToken`
and the restricted credstore token-retrieval API do not establish a usable
verification backend. Neither service was called. The trusted verifier and
per-user SID source remain unresolved.

## CPU initializer probe and source-download correction

The isolated initializer experiment was published as
`f69e4124413c8bf360deb4270cae4864e8650317` and dispatched once. Run
[48503778727](https://github.com/lyanteo/vayu-coloros-port/actions/runs/48503778727)
failed at the unauthenticated GitHub API source download with HTTP 403 rate
limiting. Its 563-byte report artifact passed SHA-256 and ZIP CRC verification.
The full source was not retrieved, the library was not loaded and the initializer
was not called. The failure establishes no engine initialization result.

The corrected downloader uses a public raw URL pinned to donor commit
`ad0c8b31e6fc99b8dca7d42b3e0c5b5d1c34acf1`. Selected GitHub metadata confirmed
the path names the same audited blob and size, and a 64-byte range matched the
previous ELF header evidence. The complete 9 MB source was not downloaded to the
phone. Full size, SHA-256, Git blob SHA-1 and ELF architecture validation remain
mandatory on the runner. The source request sends no credential. Reports now
identify the download/build/execution stage so a transport failure cannot appear
to be a tested engine failure. Thirteen synthetic reader/platform/report tests,
two C syntax checks and all three workflow shell checks passed. The corrected
version has not been dispatched; the original run was not repeated.

## Additional session and buffer evidence

Only 2,848 further function bytes were transferred, with all 33 reused ranges
and all 44 combined ranges hash-verified. Five outer functions' 2,437 disassembled
instructions were checked against retained bytes. The new sparse reference
remains incomplete and must never run. No face image or template was used.

The incoming detector argument `x1` is overwritten before it is read or saved;
its historical declared type remains unknown. The detector also changes the
caller's rotation descriptor during its orientation search. It clears 96
result bytes and 98,304 scratch bytes; transitive result writes still need
complete bounds. It fills
several 12,288-byte crop/preprocessing regions consumed by extraction, including
offsets `0`, `0x3000`, `0x6000`, `0xc000` and `0xf000`. Retained helper loops
process 64x64x3 crops; complete bounds of their callees are still unverified.

Extraction advances process-global stages 0 through 6 and may perform multiple
stages in one call. Initialized main vectors have 448 float-sized elements
(`0x700` bytes); these are parts of a separate `0x3000` packet. A generic zero
return can occur before the full operation is complete. Registration returns
11 while extraction is incomplete and later can return zero with intermediate
progress. Neither value alone establishes a completed enrollment or match.
`sec_face_liveness` can also return zero while the global block byte is set;
the full verify path rejects that block with 100. A standalone liveness zero
therefore cannot authorize a match.
The retained progress-like lookup ends at 100 at index 12; following words are
not normal progress values. Its complete bounds and valid stop rule remain
unverified. Detailed addresses and limitations are in
[`face-secfr-session-contract.json`](face-secfr-session-contract.json).

## Owned image descriptor input and transitive bounds

`native/face-cpu-frame/SecFrImageInput` now connects the existing normalizer to
the observed image argument layout. It owns packed NV21 storage and returns
fresh writable descriptor metadata with selector 0. Static assertions cover
all eight offsets in the 32-byte structure. The first valid frame fixes width
and height for the owner's lifetime, including rejection of swapped dimensions
with the same area. This addresses the observed engine allocation without a
resize path. Rebuilding metadata prevents the detector's rotation search from
altering stored source orientation. No pixels are rotated or mirrored by this
adapter. Both standalone normalization and descriptor integration tests passed
with warnings as errors, AddressSanitizer and UBSan using synthetic arrays only.
The image owner calls no donor entry point and implements no detection result.

Thirteen further helper bodies required 17,992 bytes; all 44 preceding and 57 final
ranges were hash-verified, and 4,498 new instruction words matched the retained
bytes. `SRR_checkClosedEye` ignores its incoming result-base argument `x5`.
It separately forwards landmark bytes inside the result to `getEyeRegions` and
a matrix helper; that path reads 32 landmark bytes without an observed write
to them. Other result/alignment uses remain unresolved. The gradient helper
reserves `0x2c250` bytes on the stack and is called for 64x64 planes. A future
worker must account for that stack use. Alignment and resize helper chains
still require complete bounds; no complete detector allocation contract is
claimed. Addresses and limitations are in
[`face-secfr-buffer-bounds.json`](face-secfr-buffer-bounds.json).

`getNumEnrollDB` exposes the process-global enrollment-image count. Creation
sets a database size of 30, while the observed progress-like table has normal
progress values only through index 12. The inspected update function can grow
the count beyond 12, and the outer registration function lacks a visible table
bound. A legitimate caller stop rule must be established before enrollment;
neither arbitrary clamping nor fabricated completion is implemented. No Actions
workflow was dispatched for this work, and the failed initializer was not rerun.

## Remaining repair work

A working implementation still needs verified parameter/result types, safe
buffer and template handling, per-user identity mapping, enrollment
authorization and a compatible Samsung Face 2.0 service for the inspected
configuration. Authentication can be investigated using the existing null-HAT
framework path. Enrollment authorization still needs an established mechanism.
None of these requirements may be replaced by fabricated matches or tokens.

The current phone also lacks the Samsung executable, init definition and Face
VINTF declaration found necessary by the startup audit. No candidate was
installed, no donor code was executed and no face images or templates were
used in this research.

The runner audit succeeded and its 40,473-byte artifact passed SHA-256 and ZIP
CRC validation. The initial tool suite passed 41 tests; the bounded fragment
reader then passed seven additional tests, including an independently packed
ELF fixture, ignored ranges and changed overlapping bytes.
