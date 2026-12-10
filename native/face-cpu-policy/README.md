# Fail-closed Face CPU authorization policy

This component is the security boundary for a future CPU Face HAL adapter. It
does **not** declare the proprietary `libsecFR` ABI, load a donor library, open
the camera, access biometric templates, or register an Android HAL service.

It authorizes only when the adapter supplies all of the following facts from a
completed operation:

- engine status is the observed match value (`0`);
- the engine call completed, liveness passed, and the template was valid;
- active user and generation match the request context;
- the candidate index maps to an enabled, non-zero framework face ID owned by
  that user and generation.

All other statuses, including invalid input, non-match, intermediate,
incompatible/blocked, unknown values, candidate `0` without a mapping, and
missing evidence are denied. The policy never changes thresholds, clamps
indices, fabricates completion, or turns a default candidate into success.

The current repository still needs a separately validated Samsung Face 2.0
service/camera adapter and a legitimate enrollment/template path before this
policy can be connected to Android.
