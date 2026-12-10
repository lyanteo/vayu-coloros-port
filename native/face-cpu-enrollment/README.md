# Enrollment credential guard

This standalone C++17 component implements challenge and credential-token
handling for a future software Face service. It is not connected to a HAL,
camera, credential store or biometric template store.

The only supplied production verifier returns `Unavailable`. Consequently this
component cannot authorize a real enrollment. The accepting verifier exists only
inside the synthetic unit-test executable and performs no hardware verification.

The 69-byte parser follows the current phone's static `HardwareAuthTokenUtils`
serialization: version at 0, little endian challenge/SID/authenticator ID at
1/9/17, big endian authenticator type at 25, big endian secure timestamp at 29,
and an opaque 32-byte MAC at 37. Parsing is structural validation only. A future
trusted backend must verify the entire MAC and credential context; an opaque
nonzero MAC or successful `addAuthToken` call is not verification.

`EnrollmentGate` requires a trusted active Android user and its independently
obtained secure user ID. These two IDs are different. The transport must supply
a fresh nonzero CSPRNG challenge and monotonic time. A challenge lasts at most
600 seconds, matching the current framework request. Enrollment also lasts at
most 75 seconds, matching the observed HIDL enrollment request, and never outlives
the challenge. Secure token timestamps are forwarded to the verifier rather
than compared to an unrelated normal-world clock.

Successful verification consumes the challenge and creates a ticket tied to this
gate instance and its current generation. User/SID changes, expiry, cancellation,
challenge replacement, revocation and backward clock movement invalidate it.
Stale tickets cannot authorize or cancel a later enrollment. Setting the same
user/SID preserves the current session. Gate methods are serialized by a mutex.

A future transport must obtain caller identity from Binder, enforce its caller
policy, own stable token bytes while checking, and keep workers/tickets within
the lifetime of the gate. It must check the ticket against the actual current
monotonic clock before starting capture and again before committing an enrollment.
This conservative guard allows one enrollment per challenge; callers need a new
challenge and credential authorization for another enrollment. It provides no
authorization for authentication results, feature changes or lockout resets.

Run the synthetic tests with AddressSanitizer and UndefinedBehaviorSanitizer:

```sh
python3 run_tests.py --report enrollment-validation.json
```

Use `--build-root` to select a writable temporary directory. Tests exercise mixed
byte order, exact token length, user/challenge/type mismatches, missing/rejected
verifiers, deadline overflow, both expiry limits, clock rollback, single use,
stale workers, cross-instance tickets, cancellation and user switching. No real
credential token, secret, face image or template is used.
