# CPU face frame normalization

This is the first independent input component for the offline Face repair.
It builds and runs with synthetic byte arrays only. It opens no camera, driver
or biometric service and loads no donor library.

`NormalizeToNv21` copies three bounded Y/U/V plane views into owned, tightly
packed NV21 storage. It accepts separate planes and shared interleaved UV/VU
allocations with independent row and pixel strides. It validates dimensions,
rotation, row overlap, arithmetic and the exact readable extent of every plane
before copying. Failed validation preserves the previous output. Final row
padding is optional when all active samples are readable.

The 4096-pixel dimension ceiling limits this utility's allocation. It does not
establish a matching engine's supported dimensions. Rotation is preserved as
metadata, without rotating or mirroring pixels. A future camera client must
provide plane pointers and lengths valid for the full duration of the copy.

Static inspection of the r5q conversion routine establishes an NV21-like layout
selector. Its planar selector uses the full Y row stride for chroma addressing,
so passing ordinary tightly packed I420 directly would be unsafe. This component
normalizes to NV21 without depending on that planar path. It does not declare a
complete proprietary API header or call any `sec_face_*` entry point.

Build the synthetic tests on a C++17 host:

```sh
c++ -std=c++17 -Wall -Wextra -Werror nv21_frame.cpp test_nv21_frame.cpp -o test_nv21_frame
./test_nv21_frame
```

To include AddressSanitizer and UndefinedBehaviorSanitizer and record source
hashes, run `python3 run_tests.py --sanitizers --report validation.json`.
Use `--build-root` if a specific writable temporary directory is required.

Matching, liveness, enrollment authorization, per-user identities, storage,
Samsung Face 2.0 transport and camera acquisition remain separate unfinished
work. This component alone is not a Face HAL or an installable repair.
