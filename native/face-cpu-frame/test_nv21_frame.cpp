#include "nv21_frame.h"

#include <cstdlib>
#include <iostream>
#include <limits>

using face_cpu::FrameError;
using face_cpu::NormalizeToNv21;
using face_cpu::Nv21Frame;
using face_cpu::Yuv420FrameView;

namespace {

void Require(bool condition, const char* message) {
    if (!condition) {
        std::cerr << message << '\n';
        std::exit(1);
    }
}

const std::uint8_t y[] = {1, 2, 3, 4, 99, 5, 6, 7, 8, 99,
                           9, 10, 11, 12, 99, 13, 14, 15, 16};
const std::uint8_t u[] = {21, 22, 99, 23, 24};
const std::uint8_t v[] = {31, 32, 99, 33, 34};
const std::vector<std::uint8_t> expected = {
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16,
    31, 21, 32, 22, 33, 23, 34, 24};

Yuv420FrameView Fixture() {
    return {4, 4, 90, {y, sizeof(y), 5, 1}, {u, sizeof(u), 3, 1},
            {v, sizeof(v), 3, 1}};
}

void ExpectFailure(const Yuv420FrameView& input, FrameError error) {
    Nv21Frame output{2, 2, 270, {71, 72, 73}};
    Require(NormalizeToNv21(input, output) == error, "Incorrect rejection result");
    Require(output.width == 2 && output.height == 2 && output.rotation_degrees == 270 &&
                output.bytes == std::vector<std::uint8_t>({71, 72, 73}),
            "Output changed on rejected input");
}

}  // namespace

int main() {
    Nv21Frame output;
    auto input = Fixture();
    Require(NormalizeToNv21(input, output) == FrameError::None, "Padded planar input failed");
    Require(output.bytes == expected, "Planar padding or U/V order is incorrect");
    Require(output.width == 4 && output.height == 4 && output.rotation_degrees == 90,
            "Metadata changed");

    // Two views of one interleaved allocation, with no padding after the last pixel.
    const std::uint8_t uv[] = {21, 31, 22, 32, 99, 99, 23, 33, 24, 34};
    input.u = {uv, sizeof(uv), 6, 2};
    input.v = {uv + 1, sizeof(uv) - 1, 6, 2};
    Require(NormalizeToNv21(input, output) == FrameError::None && output.bytes == expected,
            "Shared interleaved UV planes failed");
    const std::uint8_t vu[] = {31, 21, 32, 22, 99, 99, 33, 23, 34, 24};
    input.u = {vu + 1, sizeof(vu) - 1, 6, 2};
    input.v = {vu, sizeof(vu), 6, 2};
    Require(NormalizeToNv21(input, output) == FrameError::None && output.bytes == expected,
            "Shared interleaved VU planes failed");

    const std::uint8_t sparse_y[] = {1, 99, 2, 99, 99, 3, 99, 4};
    const std::uint8_t one_u[] = {21};
    const std::uint8_t one_v[] = {31};
    input = {2, 2, 0, {sparse_y, sizeof(sparse_y), 5, 2},
             {one_u, 1, 1, 1}, {one_v, 1, 1, 1}};
    Require(NormalizeToNv21(input, output) == FrameError::None &&
                output.bytes == std::vector<std::uint8_t>({1, 2, 3, 4, 31, 21}),
            "Pixel stride or minimal last-row capacity failed");
    for (int rotation : {0, 90, 180, 270}) {
        input = Fixture();
        input.rotation_degrees = rotation;
        Require(NormalizeToNv21(input, output) == FrameError::None &&
                    output.bytes == expected && output.rotation_degrees == rotation,
                "Rotation was applied to pixels or metadata was lost");
    }
    for (int rotation : {-90, 1, 360}) {
        input = Fixture();
        input.rotation_degrees = rotation;
        ExpectFailure(input, FrameError::InvalidRotation);
    }
    for (std::uint32_t dimension : {0u, 3u, face_cpu::kMaxFrameDimension + 2}) {
        input = Fixture();
        input.width = dimension;
        ExpectFailure(input, FrameError::InvalidDimensions);
        input = Fixture();
        input.height = dimension;
        ExpectFailure(input, FrameError::InvalidDimensions);
    }
    for (int plane = 0; plane < 3; ++plane) {
        input = Fixture();
        auto* selected = plane == 0 ? &input.y : plane == 1 ? &input.u : &input.v;
        selected->data = nullptr;
        ExpectFailure(input, FrameError::MissingPlane);
        input = Fixture();
        selected = plane == 0 ? &input.y : plane == 1 ? &input.u : &input.v;
        --selected->size;
        ExpectFailure(input, FrameError::PlaneTooShort);
        selected->pixel_stride = 0;
        ExpectFailure(input, FrameError::InvalidStride);
        input = Fixture();
        selected = plane == 0 ? &input.y : plane == 1 ? &input.u : &input.v;
        selected->row_stride = 1;
        ExpectFailure(input, FrameError::InvalidStride);
        selected->row_stride = std::numeric_limits<std::size_t>::max();
        ExpectFailure(input, FrameError::ArithmeticOverflow);
        input = Fixture();
        selected = plane == 0 ? &input.y : plane == 1 ? &input.u : &input.v;
        selected->pixel_stride = std::numeric_limits<std::size_t>::max();
        ExpectFailure(input, FrameError::ArithmeticOverflow);
    }
    std::cout << "NV21 normalization: synthetic layout, rotation, capacity and overflow checks passed\n";
}
