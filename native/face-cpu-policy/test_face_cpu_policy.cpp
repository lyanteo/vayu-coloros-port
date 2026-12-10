#include "face_cpu_policy.h"

#include <cassert>
#include <cstdint>
#include <vector>

using face_cpu::AuthDecision;
using face_cpu::EngineStatus;
using face_cpu::FaceCpuPolicy;
using face_cpu::IdentityRecord;
using face_cpu::VerifyObservation;

namespace {

FaceCpuPolicy Policy() {
    FaceCpuPolicy policy;
    policy.SetIdentities({
        IdentityRecord{3, 42, 1001, 7, true},
        IdentityRecord{0, 0, 1001, 7, true},
        IdentityRecord{4, 43, 1002, 7, true},
        IdentityRecord{5, 44, 1001, 6, true},
        IdentityRecord{6, 45, 1001, 7, false},
    });
    return policy;
}

VerifyObservation Match() {
    return VerifyObservation{
        static_cast<std::int32_t>(EngineStatus::Match), 3, 1001, 7, true, true, true};
}

void TestGenuineMatch() {
    auto policy = Policy();
    std::uint64_t face_id = 999;
    assert(policy.Authenticate(Match(), 1001, 7, &face_id) == AuthDecision::Accepted);
    assert(face_id == 42);
}

void TestMissingEvidenceDenied() {
    auto policy = Policy();
    const EngineStatus failures[] = {EngineStatus::InvalidInput, EngineStatus::NonMatch,
                                     EngineStatus::Intermediate, EngineStatus::IncompatibleOrBlocked};
    for (const auto status : failures) {
        auto observation = Match();
        observation.engine_status = static_cast<std::int32_t>(status);
        std::uint64_t face_id = 99;
        assert(policy.Authenticate(observation, 1001, 7, &face_id) == AuthDecision::Denied);
        assert(face_id == 0);
    }
}

void TestEveryContextMismatchDenied() {
    auto policy = Policy();
    const auto checks = {VerifyObservation{static_cast<std::int32_t>(EngineStatus::Match), 3,
                                           1001, 7, false, true, true},
                         VerifyObservation{static_cast<std::int32_t>(EngineStatus::Match), 3,
                                           1001, 7, true, false, true},
                         VerifyObservation{static_cast<std::int32_t>(EngineStatus::Match), 3,
                                           1001, 7, true, true, false},
                         VerifyObservation{static_cast<std::int32_t>(EngineStatus::Match), 3,
                                           1002, 7, true, true, true},
                         VerifyObservation{static_cast<std::int32_t>(EngineStatus::Match), 3,
                                           1001, 8, true, true, true},
                         VerifyObservation{static_cast<std::int32_t>(EngineStatus::Match), 0,
                                           1001, 7, true, true, true}};
    for (const auto& observation : checks) {
        std::uint64_t face_id = 99;
        assert(policy.Authenticate(observation, 1001, 7, &face_id) == AuthDecision::Denied);
        assert(face_id == 0);
    }
}

void TestNullOutputDenied() {
    auto policy = Policy();
    assert(policy.Authenticate(Match(), 1001, 7, nullptr) == AuthDecision::Denied);
}

void TestAmbiguousMappingDenied() {
    FaceCpuPolicy policy;
    policy.SetIdentities({IdentityRecord{3, 42, 1001, 7, true},
                          IdentityRecord{3, 43, 1001, 7, true}});
    std::uint64_t face_id = 99;
    assert(policy.Authenticate(Match(), 1001, 7, &face_id) == AuthDecision::Denied);
    assert(face_id == 0);
}

}  // namespace

int main() {
    TestGenuineMatch();
    TestMissingEvidenceDenied();
    TestEveryContextMismatchDenied();
    TestNullOutputDenied();
    TestAmbiguousMappingDenied();
    return 0;
}
