#pragma once

#include "nv21_frame.h"

#include <cstddef>
#include <type_traits>

namespace face_cpu {

// Only the image descriptor observed in immutable blob 692b2161b469c5f55d5c050c6c6a6d745de1663f.
// This does not declare the detector's other arguments or any recognition API.
struct SecFrImageDescriptor {
    const std::uint8_t* pixels = nullptr;
    std::int32_t width = 0;
    std::int32_t height = 0;
    std::int32_t row_stride = 0;
    std::int32_t allocated_y_rows = 0;
    std::int32_t rotation_degrees = 0;
    std::int32_t layout = 0;
};

static_assert(sizeof(void*) == 8, "Observed descriptor requires a 64-bit target");
static_assert(std::is_standard_layout<SecFrImageDescriptor>::value, "Descriptor layout");
static_assert(sizeof(SecFrImageDescriptor) == 32, "Observed descriptor extent");
static_assert(offsetof(SecFrImageDescriptor, pixels) == 0, "Pixel pointer offset");
static_assert(offsetof(SecFrImageDescriptor, width) == 8, "Width offset");
static_assert(offsetof(SecFrImageDescriptor, height) == 12, "Height offset");
static_assert(offsetof(SecFrImageDescriptor, row_stride) == 16, "Row stride offset");
static_assert(offsetof(SecFrImageDescriptor, allocated_y_rows) == 20, "Y rows offset");
static_assert(offsetof(SecFrImageDescriptor, rotation_degrees) == 24, "Rotation offset");
static_assert(offsetof(SecFrImageDescriptor, layout) == 28, "Layout selector offset");

// One owner per future engine lifetime, used serially on one worker. The first
// successful frame fixes geometry because the observed engine does not resize
// its BGR allocation. There is deliberately no geometry reset on this owner.
class SecFrImageInput final {
public:
    SecFrImageInput() = default;
    SecFrImageInput(const SecFrImageInput&) = delete;
    SecFrImageInput& operator=(const SecFrImageInput&) = delete;
    SecFrImageInput(SecFrImageInput&&) = delete;
    SecFrImageInput& operator=(SecFrImageInput&&) = delete;

    // Calls the bounded normalizer. Failures preserve the previous owned bytes.
    // Consumers must use a frame only after its PrepareFrame returns None.
    FrameError PrepareFrame(const Yuv420FrameView& input);

    // Fresh writable metadata: the engine's rotation search must not alter the
    // stored source orientation. The returned pixel pointer is borrowed until
    // the next successful PrepareFrame or destruction. Do not retain it across
    // those events or call this owner concurrently with a consumer.
    SecFrImageDescriptor MakeDescriptor() const noexcept;
    std::size_t byte_size() const noexcept { return frame_.bytes.size(); }

private:
    Nv21Frame frame_;
};

}  // namespace face_cpu
