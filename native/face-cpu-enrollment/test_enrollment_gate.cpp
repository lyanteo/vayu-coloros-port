#include "enrollment_gate.h"

#include <array>
#include <cstdlib>
#include <iostream>
#include <limits>

using namespace face_cpu;

namespace {

void Require(bool condition, const char* message) {
    if (!condition) {
        std::cerr << message << '\n';
        std::exit(1);
    }
}

// Deliberately synthetic, independently laid out bytes. This is not a valid
// hardware token and is never passed to Android or a native donor engine.
std::array<std::uint8_t, kCredentialHatBytes> Fixture() {
    std::array<std::uint8_t, kCredentialHatBytes> bytes{};
    bytes[1] = 0x08; bytes[2] = 0x07; bytes[3] = 0x06; bytes[4] = 0x05;
    bytes[5] = 0x04; bytes[6] = 0x03; bytes[7] = 0x02; bytes[8] = 0x01;
    bytes[9] = 0x18; bytes[10] = 0x17; bytes[11] = 0x16; bytes[12] = 0x15;
    bytes[13] = 0x14; bytes[14] = 0x13; bytes[15] = 0x12; bytes[16] = 0x11;
    bytes[17] = 0x28; bytes[18] = 0x27; bytes[19] = 0x26; bytes[20] = 0x25;
    bytes[21] = 0x24; bytes[22] = 0x23; bytes[23] = 0x22; bytes[24] = 0x21;
    bytes[28] = 1;
    bytes[29] = 0x31; bytes[30] = 0x32; bytes[31] = 0x33; bytes[32] = 0x34;
    bytes[33] = 0x35; bytes[34] = 0x36; bytes[35] = 0x37; bytes[36] = 0x38;
    bytes[37] = 0x99; bytes[68] = 0x77;
    return bytes;
}

constexpr std::uint64_t kChallenge = 0x0102030405060708;
constexpr std::uint64_t kSid = 0x1112131415161718;

// Test-only transport stand-in. It cannot validate hardware MACs.
class SyntheticVerifier final : public CredentialVerifier {
public:
    CredentialVerification result = CredentialVerification::Rejected;
    int calls = 0;
    CredentialVerification Verify(const std::uint8_t* token, std::size_t size,
                                   std::uint64_t sid, std::uint64_t challenge) noexcept override {
        ++calls;
        Require(size == 69 && sid == kSid && challenge == kChallenge,
                "Verifier expected context changed");
        Require(token[37] == 0x99 && token[68] == 0x77, "MAC bytes were not forwarded intact");
        return result;
    }
};

void Prepare(EnrollmentGate& gate, std::uint32_t seconds = 600) {
    gate.SetActiveUser(0, kSid);
    Require(gate.IssueChallenge(kChallenge, 1000, seconds) == EnrollmentCheck::ChallengeIssued,
            "Challenge setup failed");
}

}  // namespace

int main() {
    const auto fixture = Fixture();
    CredentialHatFields fields;
    Require(ParseCredentialHat(fixture.data(), fixture.size(), fields), "Valid layout rejected");
    Require(fields.challenge == kChallenge && fields.secure_user_id == kSid &&
                fields.authenticator_id == 0x2122232425262728 &&
                fields.authenticator_type == 1 && fields.secure_timestamp_ms == 0x3132333435363738,
            "Mixed endian layout decoded incorrectly");
    for (std::size_t size = 0; size <= 70; ++size) {
        if (size == 69) continue;
        fields.challenge = 123;
        Require(!ParseCredentialHat(fixture.data(), size, fields) && fields.challenge == 123,
                "Invalid length was accepted or output changed");
    }
    Require(!ParseCredentialHat(nullptr, 69, fields), "Null token accepted");
    auto changed = fixture; changed[0] = 1;
    Require(!ParseCredentialHat(changed.data(), changed.size(), fields), "Unknown version accepted");

    EnrollmentGate gate;
    EnrollmentTicket ticket;
    SyntheticVerifier verifier;
    Require(gate.IssueChallenge(kChallenge, 1000, 600) == EnrollmentCheck::NoActiveUser,
            "Challenge accepted without user");
    gate.SetActiveUser(0, 0);
    Require(gate.IssueChallenge(kChallenge, 1000, 600) == EnrollmentCheck::NoActiveUser,
            "Zero SID accepted");
    Prepare(gate);
    UnavailableCredentialVerifier unavailable;
    Require(gate.BeginEnrollment(fixture.data(), 69, 1001, unavailable, ticket) ==
                EnrollmentCheck::VerifierUnavailable && !gate.EnrollmentStillAuthorized(ticket, 1001),
            "Default backend granted enrollment");
    Require(gate.BeginEnrollment(fixture.data(), 69, 1002, verifier, ticket) ==
                EnrollmentCheck::VerifierRejected && verifier.calls == 1,
            "Rejected verifier granted enrollment");

    for (const auto offset : {0, 1, 9, 25, 28}) {
        Prepare(gate);
        changed = fixture;
        changed[offset] ^= 0x80;
        const int calls = verifier.calls;
        Require(gate.BeginEnrollment(changed.data(), 69, 1001, verifier, ticket) != EnrollmentCheck::Authorized &&
                    verifier.calls == calls && !gate.EnrollmentStillAuthorized(ticket, 1001),
                "Malformed or unrelated token reached verifier");
    }
    Prepare(gate);
    changed = fixture;
    for (std::size_t i = 29; i < 37; ++i) changed[i] = 0;
    Require(gate.BeginEnrollment(changed.data(), 69, 1001, verifier, ticket) ==
                EnrollmentCheck::InvalidSecureTimestamp, "Zero timestamp accepted");

    verifier.result = CredentialVerification::Verified;
    Prepare(gate);
    Require(gate.BeginEnrollment(fixture.data(), 69, 1001, verifier, ticket) == EnrollmentCheck::Authorized,
            "Synthetic verified result rejected");
    Require(gate.EnrollmentStillAuthorized(ticket, 1002), "Active synthetic enrollment lost");
    gate.SetActiveUser(0, kSid);
    Require(gate.EnrollmentStillAuthorized(ticket, 1002), "Setting the same user cancelled enrollment");
    EnrollmentTicket denied_ticket;
    Require(gate.BeginEnrollment(fixture.data(), 69, 1002, verifier, denied_ticket) == EnrollmentCheck::AlreadyEnrolling &&
                !gate.EnrollmentStillAuthorized(denied_ticket, 1002),
            "Second enrollment started with consumed challenge");
    Require(!gate.EnrollmentStillAuthorized(ticket, 76001), "75 second limit not enforced");
    Require(gate.BeginEnrollment(fixture.data(), 69, 76001, verifier, ticket) == EnrollmentCheck::InvalidChallenge,
            "Consumed challenge reused after timeout");

    Prepare(gate, 1);
    Require(gate.BeginEnrollment(fixture.data(), 69, 1999, verifier, ticket) == EnrollmentCheck::Authorized,
            "Just-before-expiry token rejected");
    Require(!gate.EnrollmentStillAuthorized(ticket, 2000), "Enrollment outlived challenge");
    Prepare(gate, 1);
    Require(gate.BeginEnrollment(fixture.data(), 69, 2000, verifier, ticket) == EnrollmentCheck::Expired,
            "Expired challenge authorized");

    Prepare(gate);
    Require(gate.BeginEnrollment(fixture.data(), 69, 999, verifier, ticket) == EnrollmentCheck::ClockRegression,
            "Clock regression accepted");
    Prepare(gate);
    Require(gate.BeginEnrollment(fixture.data(), 69, 1002, verifier, ticket) == EnrollmentCheck::Authorized,
            "Synthetic enrollment setup failed");
    Require(!gate.EnrollmentStillAuthorized(ticket, 1001) && !gate.EnrollmentStillAuthorized(ticket, 1003),
            "Clock regression did not permanently invalidate grant");

    for (int action = 0; action < 4; ++action) {
        Prepare(gate);
        Require(gate.BeginEnrollment(fixture.data(), 69, 1001, verifier, ticket) == EnrollmentCheck::Authorized,
                "Synthetic enrollment setup failed");
        if (action == 0) gate.CancelEnrollment(ticket);
        if (action == 1) gate.RevokeChallenge();
        if (action == 2) gate.SetActiveUser(10, kSid);
        if (action == 3) gate.SetActiveUser(0, kSid + 1);
        Require(!gate.EnrollmentStillAuthorized(ticket, 1002), "User change or cancellation retained grant");
    }
    Prepare(gate);
    Require(gate.IssueChallenge(0, 1001, 600) == EnrollmentCheck::InvalidChallenge &&
                gate.BeginEnrollment(fixture.data(), 69, 1002, verifier, ticket) == EnrollmentCheck::InvalidChallenge,
            "Invalid replacement retained previous challenge");
    Require(gate.IssueChallenge(kChallenge, 1000, 601) == EnrollmentCheck::InvalidChallenge,
            "Unbounded challenge duration accepted");
    Require(gate.IssueChallenge(kChallenge, std::numeric_limits<std::uint64_t>::max(), 1) ==
                EnrollmentCheck::InvalidChallenge, "Deadline overflow accepted");
    gate.ClearActiveUser();
    Require(gate.BeginEnrollment(fixture.data(), 69, 1001, verifier, ticket) == EnrollmentCheck::NoActiveUser,
            "Cleared user authorized");
    Prepare(gate);
    Require(gate.BeginEnrollment(fixture.data(), 69, 1001, verifier, ticket) == EnrollmentCheck::Authorized,
            "Old synthetic enrollment setup failed");
    const EnrollmentTicket stale_ticket = ticket;
    gate.CancelEnrollment(ticket);
    Prepare(gate);
    Require(gate.BeginEnrollment(fixture.data(), 69, 1002, verifier, ticket) == EnrollmentCheck::Authorized,
            "New synthetic enrollment setup failed");
    Require(!gate.EnrollmentStillAuthorized(stale_ticket, 1000), "Stale worker obtained new grant");
    gate.CancelEnrollment(stale_ticket);
    Require(gate.EnrollmentStillAuthorized(ticket, 1003), "Stale cancellation revoked current enrollment");
    EnrollmentGate other_gate;
    Prepare(other_gate);
    EnrollmentTicket other_ticket;
    Require(other_gate.BeginEnrollment(fixture.data(), 69, 1002, verifier, other_ticket) ==
                EnrollmentCheck::Authorized, "Other synthetic gate setup failed");
    Require(!other_gate.EnrollmentStillAuthorized(ticket, 1003), "Ticket crossed gate instances");
    other_gate.CancelEnrollment(ticket);
    Require(other_gate.EnrollmentStillAuthorized(other_ticket, 1003), "Foreign cancellation revoked gate");
    std::cout << "Enrollment gate: synthetic layout, context, expiry, revocation and backend denial passed\n";
}
