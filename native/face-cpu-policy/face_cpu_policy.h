#pragma once

#include <cstdint>
#include <vector>

namespace face_cpu {

// Values observed at the standalone CPU engine boundary.  Unknown values are
// deliberately not treated as success.
enum class EngineStatus : std::int32_t {
    Match = 0,
    InvalidInput = 1,
    NonMatch = 10,
    Intermediate = 11,
    IncompatibleOrBlocked = 100,
};

struct IdentityRecord {
    std::int32_t engine_candidate_index = -1;
    std::uint64_t face_id = 0;
    std::uint64_t user_id = 0;
    std::uint32_t generation = 0;
    bool enabled = false;
};

// This is an adapter result, not a proprietary engine ABI declaration.  The
// future HAL adapter must populate every field from a completed engine call.
struct VerifyObservation {
    std::int32_t engine_status = static_cast<std::int32_t>(EngineStatus::InvalidInput);
    std::int32_t candidate_index = -1;
    std::uint64_t active_user_id = 0;
    std::uint32_t generation = 0;
    bool liveness_passed = false;
    bool template_valid = false;
    bool engine_call_completed = false;
};

enum class AuthDecision {
    Denied,
    Accepted,
};

class FaceCpuPolicy final {
public:
    // Replaces the complete mapping. Records with zero IDs, disabled state, or
    // a negative candidate index are retained only as non-authorizing entries.
    void SetIdentities(std::vector<IdentityRecord> identities);

    // Returns Accepted only for a completed genuine match with a valid,
    // enabled identity belonging to the active user and current generation.
    // No default candidate, score, or unknown engine status can authorize.
    AuthDecision Authenticate(const VerifyObservation& observation,
                              std::uint64_t active_user_id,
                              std::uint32_t generation,
                              std::uint64_t* face_id) const noexcept;

private:
    std::vector<IdentityRecord> identities_;
};

}  // namespace face_cpu
