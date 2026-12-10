#include "nv21_frame.h"

#include <limits>
#include <new>
#include <utility>

namespace face_cpu {
namespace {

bool CheckedMultiply(std::size_t a, std::size_t b, std::size_t& result) {
    if (b != 0 && a > std::numeric_limits<std::size_t>::max() / b) return false;
    result = a * b;
    return true;
}

bool CheckedAdd(std::size_t a, std::size_t b, std::size_t& result) {
    if (a > std::numeric_limits<std::size_t>::max() - b) return false;
    result = a + b;
    return true;
}

FrameError ValidatePlane(const PlaneView& plane, std::size_t columns,
                         std::size_t rows) {
    if (plane.data == nullptr) return FrameError::MissingPlane;
    if (plane.pixel_stride == 0 || plane.row_stride == 0) return FrameError::InvalidStride;
    std::size_t row_bytes;
    std::size_t preceding_rows;
    std::size_t required;
    if (!CheckedMultiply(columns - 1, plane.pixel_stride, row_bytes) ||
        !CheckedAdd(row_bytes, 1, row_bytes) ||
        !CheckedMultiply(rows - 1, plane.row_stride, preceding_rows) ||
        !CheckedAdd(preceding_rows, row_bytes, required)) {
        return FrameError::ArithmeticOverflow;
    }
    if (plane.row_stride < row_bytes) return FrameError::InvalidStride;
    if (plane.size < required) return FrameError::PlaneTooShort;
    return FrameError::None;
}

}  // namespace

FrameError NormalizeToNv21(const Yuv420FrameView& input, Nv21Frame& output) {
    if (input.width == 0 || input.height == 0 || input.width % 2 != 0 ||
        input.height % 2 != 0 || input.width > kMaxFrameDimension ||
        input.height > kMaxFrameDimension) {
        return FrameError::InvalidDimensions;
    }
    if (input.rotation_degrees != 0 && input.rotation_degrees != 90 &&
        input.rotation_degrees != 180 && input.rotation_degrees != 270) {
        return FrameError::InvalidRotation;
    }
    FrameError error = ValidatePlane(input.y, input.width, input.height);
    if (error != FrameError::None) return error;
    error = ValidatePlane(input.u, input.width / 2, input.height / 2);
    if (error != FrameError::None) return error;
    error = ValidatePlane(input.v, input.width / 2, input.height / 2);
    if (error != FrameError::None) return error;

    const std::size_t width = input.width;
    const std::size_t height = input.height;
    std::size_t y_bytes;
    std::size_t total;
    if (!CheckedMultiply(width, height, y_bytes) ||
        !CheckedAdd(y_bytes, y_bytes / 2, total)) {
        return FrameError::ArithmeticOverflow;
    }
    Nv21Frame normalized;
    try {
        normalized.bytes.resize(total);
    } catch (const std::bad_alloc&) {
        return FrameError::AllocationFailed;
    }
    normalized.width = input.width;
    normalized.height = input.height;
    normalized.rotation_degrees = input.rotation_degrees;
    for (std::size_t row = 0; row < height; ++row) {
        for (std::size_t column = 0; column < width; ++column) {
            normalized.bytes[row * width + column] =
                input.y.data[row * input.y.row_stride + column * input.y.pixel_stride];
        }
    }
    for (std::size_t row = 0; row < height / 2; ++row) {
        for (std::size_t column = 0; column < width / 2; ++column) {
            const std::size_t destination = y_bytes + row * width + column * 2;
            normalized.bytes[destination] =
                input.v.data[row * input.v.row_stride + column * input.v.pixel_stride];
            normalized.bytes[destination + 1] =
                input.u.data[row * input.u.row_stride + column * input.u.pixel_stride];
        }
    }
    output = std::move(normalized);
    return FrameError::None;
}

}  // namespace face_cpu
