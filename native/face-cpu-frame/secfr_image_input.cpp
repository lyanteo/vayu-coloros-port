#include "secfr_image_input.h"

namespace face_cpu {

FrameError SecFrImageInput::PrepareFrame(const Yuv420FrameView& input) {
    // These are the outer detector's observed lower bound and this utility's
    // own upper allocation limit, not validated recognition dimensions.
    if (input.width < 64 || input.height < 64 || input.width % 2 != 0 ||
        input.height % 2 != 0 || input.width > kMaxFrameDimension ||
        input.height > kMaxFrameDimension) {
        return FrameError::InvalidDimensions;
    }
    if (!frame_.bytes.empty() &&
        (input.width != frame_.width || input.height != frame_.height)) {
        return FrameError::GeometryChanged;
    }
    return NormalizeToNv21(input, frame_);
}

SecFrImageDescriptor SecFrImageInput::MakeDescriptor() const noexcept {
    if (frame_.bytes.empty()) return {};
    return {frame_.bytes.data(), static_cast<std::int32_t>(frame_.width),
            static_cast<std::int32_t>(frame_.height),
            static_cast<std::int32_t>(frame_.width),
            static_cast<std::int32_t>(frame_.height), frame_.rotation_degrees, 0};
}

}  // namespace face_cpu
