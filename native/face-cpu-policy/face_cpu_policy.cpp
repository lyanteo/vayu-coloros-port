#include "face_cpu_policy.h"

#include <algorithm>
#include <utility>

namespace face_cpu {

void FaceCpuPolicy::SetIdentities(std::vector<IdentityRecord> identities) {
    identities_ = std::move(identities);
}

AuthDecision FaceCpuPolicy::Authenticate(const VerifyObservation& observation,
                                         std::uint64_t active_user_id,
                                         std::uint32_t generation,
                                         std::uint64_t* face_id) const noexcept {
    if (face_id == nullptr) return AuthDecision::Denied;
    *face_id = 0;

    if (!observation.engine_call_completed || !observation.liveness_passed ||
        !observation.template_valid ||
        observation.engine_status != static_cast<std::int32_t>(EngineStatus::Match) ||
        observation.active_user_id != active_user_id || observation.generation != generation ||
        observation.candidate_index < 0 || active_user_id == 0 || generation == 0) {
        return AuthDecision::Denied;
    }

    const IdentityRecord* match = nullptr;
    for (const auto& identity : identities_) {
        if (!identity.enabled || identity.engine_candidate_index != observation.candidate_index ||
            identity.user_id != active_user_id || identity.generation != generation ||
            identity.face_id == 0) {
            continue;
        }
        // An ambiguous candidate-to-ID mapping must fail closed.
        if (match != nullptr) return AuthDecision::Denied;
        match = &identity;
    }
    if (match == nullptr) return AuthDecision::Denied;

    *face_id = match->face_id;
    return AuthDecision::Accepted;
}

}  // namespace face_cpu
