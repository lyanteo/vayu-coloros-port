#include "secfr_image_input.h"

#include <algorithm>
#include <cstdlib>
#include <iostream>
#include <vector>

using face_cpu::FrameError;
using face_cpu::SecFrImageInput;
using face_cpu::Yuv420FrameView;

namespace {

void Require(bool condition, const char* message) {
    if (!condition) {
        std::cerr << message << '\n';
        std::exit(1);
    }
}

struct Fixture {
    std::uint32_t width;
    std::uint32_t height;
    std::size_t y_stride;
    std::size_t chroma_stride;
    std::vector<std::uint8_t> y;
    std::vector<std::uint8_t> uv;

    Fixture(std::uint32_t w = 64, std::uint32_t h = 96)
        : width(w), height(h), y_stride(w + 3), chroma_stride(w + 4),
          y((h - 1) * y_stride + w, 0xee),
          uv((h / 2 - 1) * chroma_stride + w, 0xdd) {
        for (std::size_t row = 0; row < height; ++row) {
            for (std::size_t col = 0; col < width; ++col) {
                y[row * y_stride + col] = static_cast<std::uint8_t>((row * 13 + col) % 200);
            }
        }
        for (std::size_t row = 0; row < height / 2; ++row) {
            for (std::size_t col = 0; col < width / 2; ++col) {
                uv[row * chroma_stride + 2 * col] = 101;
                uv[row * chroma_stride + 2 * col + 1] = 151;
            }
        }
    }

    Yuv420FrameView View(int rotation = 90) const {
        return {width, height, rotation, {y.data(), y.size(), y_stride, 1},
                {uv.data(), uv.size(), chroma_stride, 2},
                {uv.data() + 1, uv.size() - 1, chroma_stride, 2}};
    }
};

void CheckBytes(const SecFrImageInput& owner, const Fixture& fixture) {
    const auto d = owner.MakeDescriptor();
    Require(d.pixels != nullptr && d.width == 64 && d.height == 96 &&
                d.row_stride == 64 && d.allocated_y_rows == 96 && d.layout == 0,
            "Image descriptor does not describe the owned NV21 bytes");
    const std::size_t pixels = 64 * 96;
    Require(owner.byte_size() == pixels * 3 / 2, "Incorrect exact image allocation");
    for (std::size_t row = 0; row < 96; ++row) {
        for (std::size_t col = 0; col < 64; ++col) {
            Require(d.pixels[row * 64 + col] == fixture.y[row * fixture.y_stride + col],
                    "Luma was rotated, mirrored or copied with padding");
        }
    }
    for (std::size_t i = pixels; i < owner.byte_size(); i += 2) {
        Require(d.pixels[i] == 151 && d.pixels[i + 1] == 101, "NV21 chroma order");
    }
}

}  // namespace

int main() {
    SecFrImageInput owner;
    Require(owner.MakeDescriptor().pixels == nullptr && owner.byte_size() == 0,
            "Unprepared owner exposed a usable descriptor");
    Fixture fixture;
    auto bad = fixture.View();
    --bad.v.size;
    Require(owner.PrepareFrame(bad) == FrameError::PlaneTooShort && owner.byte_size() == 0,
            "Invalid first frame bound the owner");
    for (int rotation : {0, 90, 180, 270}) {
        Require(owner.PrepareFrame(fixture.View(rotation)) == FrameError::None,
                "Valid frame rejected");
        CheckBytes(owner, fixture);
        auto writable = owner.MakeDescriptor();
        Require(writable.rotation_degrees == rotation, "Source rotation lost");
        writable.rotation_degrees = -77;
        writable.width = 999;
        Require(writable.rotation_degrees == -77 && writable.width == 999,
                "Metadata copy is not writable");
        const auto fresh = owner.MakeDescriptor();
        Require(fresh.rotation_degrees == rotation && fresh.width == 64,
                "Engine metadata mutation leaked into source frame");
    }
    const auto before = owner.MakeDescriptor();
    const std::vector<std::uint8_t> bytes(before.pixels, before.pixels + owner.byte_size());
    for (int rotation : {-90, 1, 360}) {
        Require(owner.PrepareFrame(fixture.View(rotation)) == FrameError::InvalidRotation,
                "Invalid rotation accepted");
    }
    Fixture swapped(96, 64);  // Same pixel count must still be rejected.
    Require(owner.PrepareFrame(swapped.View()) == FrameError::GeometryChanged,
            "Changed geometry reused the engine allocation");
    bad = fixture.View();
    --bad.y.size;
    Require(owner.PrepareFrame(bad) == FrameError::PlaneTooShort, "Truncated luma accepted");
    const auto after = owner.MakeDescriptor();
    Require(after.pixels == before.pixels && after.rotation_degrees == before.rotation_degrees &&
                std::equal(bytes.begin(), bytes.end(), after.pixels),
            "Rejected frame changed previous owned bytes or metadata");
    std::fill(fixture.y.begin(), fixture.y.end(), 7);
    Require(std::equal(bytes.begin(), bytes.end(), after.pixels), "Image aliases source planes");
    Require(owner.PrepareFrame(fixture.View(180)) == FrameError::None, "Next valid frame rejected");
    Require(owner.MakeDescriptor().pixels[0] == 7 && owner.MakeDescriptor().rotation_degrees == 180,
            "New frame did not replace owned input");
    for (std::uint32_t dimension : {0u, 32u, 63u, 65u, face_cpu::kMaxFrameDimension + 2}) {
        SecFrImageInput invalid;
        bad = fixture.View();
        bad.width = dimension;
        Require(invalid.PrepareFrame(bad) == FrameError::InvalidDimensions,
                "Unsupported input dimensions accepted");
    }
    SecFrImageInput independent;
    Require(independent.PrepareFrame(swapped.View()) == FrameError::None,
            "A separate owner inherited another engine lifetime's geometry");
    std::cout << "secFR image input: synthetic normalization, ownership, geometry and mutable metadata checks passed\n";
}
