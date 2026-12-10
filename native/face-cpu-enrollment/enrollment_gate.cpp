#include "enrollment_gate.h"

#include <limits>

namespace face_cpu {
namespace {

std::uint64_t ReadLittle64(const std::uint8_t* bytes) {
    std::uint64_t value = 0;
    for (std::size_t i = 0; i < 8; ++i) value |= std::uint64_t{bytes[i]} << (i * 8);
    return value;
}

std::uint64_t ReadBig(const std::uint8_t* bytes, std::size_t size) {
    std::uint64_t value = 0;
    for (std::size_t i = 0; i < size; ++i) value = (value << 8) | bytes[i];
    return value;
}

}  // namespace

bool ParseCredentialHat(const std::uint8_t* bytes, std::size_t size,
                        CredentialHatFields& output) {
    if (bytes == nullptr || size != kCredentialHatBytes || bytes[0] != 0) return false;
    CredentialHatFields parsed;
    parsed.challenge = ReadLittle64(bytes + 1);
    parsed.secure_user_id = ReadLittle64(bytes + 9);
    parsed.authenticator_id = ReadLittle64(bytes + 17);
    parsed.authenticator_type = static_cast<std::uint32_t>(ReadBig(bytes + 25, 4));
    parsed.secure_timestamp_ms = ReadBig(bytes + 29, 8);
    output = parsed;
    return true;
}

void EnrollmentGate::Invalidate() {
    if (generation_ == std::numeric_limits<std::uint64_t>::max()) generation_exhausted_ = true;
    else ++generation_;
    challenge_ = 0;
    issued_ms_ = 0;
    expires_ms_ = 0;
    last_now_ms_ = 0;
    enrollment_expires_ms_ = 0;
    enrolling_ = false;
}

void EnrollmentGate::SetActiveUser(std::int32_t android_user_id,
                                  std::uint64_t secure_user_id) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (has_user_ && android_user_id == android_user_id_ && secure_user_id == secure_user_id_) return;
    Invalidate();
    has_user_ = android_user_id >= 0 && secure_user_id != 0;
    android_user_id_ = has_user_ ? android_user_id : -1;
    secure_user_id_ = has_user_ ? secure_user_id : 0;
}

void EnrollmentGate::ClearActiveUser() {
    SetActiveUser(-1, 0);
}

EnrollmentCheck EnrollmentGate::IssueChallenge(std::uint64_t challenge, std::uint64_t now_ms,
                                              std::uint32_t timeout_seconds) {
    std::lock_guard<std::mutex> lock(mutex_);
    Invalidate();
    if (!has_user_) return EnrollmentCheck::NoActiveUser;
    if (generation_exhausted_ || challenge == 0 || timeout_seconds == 0 || timeout_seconds > 600) {
        return EnrollmentCheck::InvalidChallenge;
    }
    const std::uint64_t duration = std::uint64_t{timeout_seconds} * 1000;
    if (now_ms > std::numeric_limits<std::uint64_t>::max() - duration) {
        return EnrollmentCheck::InvalidChallenge;
    }
    challenge_ = challenge;
    issued_ms_ = now_ms;
    last_now_ms_ = now_ms;
    expires_ms_ = now_ms + duration;
    return EnrollmentCheck::ChallengeIssued;
}

EnrollmentCheck EnrollmentGate::CheckTime(std::uint64_t now_ms) {
    if (!has_user_) return EnrollmentCheck::NoActiveUser;
    if (challenge_ == 0 && !enrolling_) return EnrollmentCheck::InvalidChallenge;
    if (now_ms < last_now_ms_ || now_ms < issued_ms_) {
        Invalidate();
        return EnrollmentCheck::ClockRegression;
    }
    last_now_ms_ = now_ms;
    if (now_ms >= expires_ms_) {
        Invalidate();
        return EnrollmentCheck::Expired;
    }
    return EnrollmentCheck::Authorized;
}

EnrollmentCheck EnrollmentGate::BeginEnrollment(const std::uint8_t* token, std::size_t size,
                                               std::uint64_t now_ms,
                                               CredentialVerifier& verifier,
                                               EnrollmentTicket& ticket) {
    std::lock_guard<std::mutex> lock(mutex_);
    ticket = EnrollmentTicket{};
    const EnrollmentCheck context = CheckTime(now_ms);
    if (context != EnrollmentCheck::Authorized) return context;
    if (enrolling_) return EnrollmentCheck::AlreadyEnrolling;
    CredentialHatFields fields;
    if (!ParseCredentialHat(token, size, fields)) return EnrollmentCheck::MalformedToken;
    if (fields.challenge != challenge_) return EnrollmentCheck::WrongChallenge;
    if (fields.secure_user_id != secure_user_id_) return EnrollmentCheck::WrongSecureUser;
    if (fields.authenticator_type != kPasswordAuthenticator) return EnrollmentCheck::WrongAuthenticator;
    if (fields.secure_timestamp_ms == 0) return EnrollmentCheck::InvalidSecureTimestamp;
    const CredentialVerification verified = verifier.Verify(token, size, secure_user_id_, challenge_);
    if (verified == CredentialVerification::Unavailable) return EnrollmentCheck::VerifierUnavailable;
    if (verified != CredentialVerification::Verified) return EnrollmentCheck::VerifierRejected;
    // Never grant longer than the original challenge or the observed 75 s
    // enrollment timeout. Subtraction is safe after CheckTime proved now < expiry.
    const std::uint64_t remaining = expires_ms_ - now_ms;
    enrollment_expires_ms_ = now_ms + (remaining < 75000 ? remaining : 75000);
    enrolling_ = true;
    challenge_ = 0;  // This challenge cannot start another enrollment.
    ticket.owner_ = this;
    ticket.generation_ = generation_;
    return EnrollmentCheck::Authorized;
}

bool EnrollmentGate::EnrollmentStillAuthorized(const EnrollmentTicket& ticket, std::uint64_t now_ms) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (!enrolling_ || ticket.owner_ != this || ticket.generation_ == 0 ||
        ticket.generation_ != generation_) return false;
    if (CheckTime(now_ms) != EnrollmentCheck::Authorized || !enrolling_) return false;
    if (now_ms >= enrollment_expires_ms_) {
        Invalidate();
        return false;
    }
    return true;
}

void EnrollmentGate::RevokeChallenge() {
    std::lock_guard<std::mutex> lock(mutex_);
    Invalidate();
}

void EnrollmentGate::CancelEnrollment(const EnrollmentTicket& ticket) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (enrolling_ && ticket.owner_ == this && ticket.generation_ != 0 &&
        ticket.generation_ == generation_) Invalidate();
}

}  // namespace face_cpu
