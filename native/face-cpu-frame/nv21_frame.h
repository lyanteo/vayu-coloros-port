#pragma once

#include <cstddef>
#include <cstdint>
#include <vector>

namespace face_cpu {

// Views are supplied by a future camera client. No camera is opened here.
// size must describe readable memory starting at data, including row padding.
struct PlaneView {
    const std::uint8_t* data;
    std::size_t size;
    std::size_t row_stride;
    std::size_t pixel_stride;
};

struct Yuv420FrameView {
    std::uint32_t width;
    std::uint32_t height;
    int rotation_degrees;
    PlaneView y;
    PlaneView u;
    PlaneView v;
};

// Owns tightly packed Y followed by interleaved VU. Rotation is metadata;
// normalization does not rotate or mirror pixels.
struct Nv21Frame {
    std::uint32_t width = 0;
    std::uint32_t height = 0;
    int rotation_degrees = 0;
    std::vector<std::uint8_t> bytes;
};

enum class FrameError {
    None,
    InvalidDimensions,
    InvalidRotation,
    MissingPlane,
    InvalidStride,
    PlaneTooShort,
    ArithmeticOverflow,
    AllocationFailed,
    GeometryChanged,
};

// A memory budget for this utility, not a claim about any matching engine.
inline constexpr std::uint32_t kMaxFrameDimension = 4096;

// Validates every plane before reading pixels. output is unchanged on error.
// This function neither loads an engine nor performs biometric recognition.
FrameError NormalizeToNv21(const Yuv420FrameView& input, Nv21Frame& output);

}  // namespace face_cpu
