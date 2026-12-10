#pragma once

#include <cstddef>
#include <cstdint>
#include <mutex>

namespace face_cpu {

inline constexpr std::size_t kCredentialHatBytes = 69;
inline constexpr std::uint32_t kPasswordAuthenticator = 1;

// Android's packed HAT uses little endian IDs and network-order type/time.
// These are decoded fields, not proof that a credential was authenticated.
struct CredentialHatFields {
    std::uint64_t challenge = 0;
    std::uint64_t secure_user_id = 0;
    std::uint64_t authenticator_id = 0;
    std::uint32_t authenticator_type = 0;
    std::uint64_t secure_timestamp_ms = 0;
};

bool ParseCredentialHat(const std::uint8_t* bytes, std::size_t size,
                        CredentialHatFields& output);

enum class CredentialVerification { Verified, Rejected, Unavailable };

class CredentialVerifier {
public:
    virtual ~CredentialVerifier() = default;
    // A real backend must verify the MAC, credential type, expected SID and
    // challenge, and its secure-clock validity. Parsing alone cannot do this.
    // Called synchronously under the gate lock; implementations must not reenter
    // this gate, retain the token pointer or mutate its bytes.
    virtual CredentialVerification Verify(const std::uint8_t* token, std::size_t size,
                                           std::uint64_t expected_sid,
                                           std::uint64_t expected_challenge) noexcept = 0;
};

// The only supplied production backend denies every request.
class UnavailableCredentialVerifier final : public CredentialVerifier {
public:
    CredentialVerification Verify(const std::uint8_t*, std::size_t,
                                   std::uint64_t, std::uint64_t) noexcept override {
        return CredentialVerification::Unavailable;
    }
};

enum class EnrollmentCheck {
    ChallengeIssued,
    Authorized,
    NoActiveUser,
    InvalidChallenge,
    Expired,
    ClockRegression,
    MalformedToken,
    WrongChallenge,
    WrongSecureUser,
    WrongAuthenticator,
    InvalidSecureTimestamp,
    VerifierUnavailable,
    VerifierRejected,
    AlreadyEnrolling,
};

class EnrollmentGate;

class EnrollmentTicket {
public:
    EnrollmentTicket() = default;
private:
    friend class EnrollmentGate;
    const EnrollmentGate* owner_ = nullptr;
    std::uint64_t generation_ = 0;
};

class EnrollmentGate {
public:
    // SID comes from a trusted credential source, not the submitted token.
    // Android user ID 0 is valid; secure user ID 0 is rejected.
    void SetActiveUser(std::int32_t android_user_id, std::uint64_t secure_user_id);
    void ClearActiveUser();

    // The transport must obtain a fresh nonzero CSPRNG challenge. Time inputs
    // must use one monotonic clock. The inspected framework requests 600 s.
    EnrollmentCheck IssueChallenge(std::uint64_t challenge, std::uint64_t now_ms,
                                    std::uint32_t timeout_seconds);
    EnrollmentCheck BeginEnrollment(const std::uint8_t* token, std::size_t size,
                                    std::uint64_t now_ms, CredentialVerifier& verifier,
                                    EnrollmentTicket& ticket);
    bool EnrollmentStillAuthorized(const EnrollmentTicket& ticket, std::uint64_t now_ms);
    void RevokeChallenge();
    void CancelEnrollment(const EnrollmentTicket& ticket);

private:
    void Invalidate();
    EnrollmentCheck CheckTime(std::uint64_t now_ms);

    std::mutex mutex_;
    bool has_user_ = false;
    std::int32_t android_user_id_ = -1;
    std::uint64_t secure_user_id_ = 0;
    std::uint64_t challenge_ = 0;
    std::uint64_t issued_ms_ = 0;
    std::uint64_t expires_ms_ = 0;
    std::uint64_t last_now_ms_ = 0;
    std::uint64_t enrollment_expires_ms_ = 0;
    std::uint64_t generation_ = 0;
    bool generation_exhausted_ = false;
    bool enrolling_ = false;
};

}  // namespace face_cpu
