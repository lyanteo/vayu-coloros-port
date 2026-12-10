// Runner-only experimental detector invocation. This is not a supported API
// header, matcher, Android service or installable HAL. Donor code is never run
// by --self-test, which uses synthetic pixels and our own frame component only.
#include "secfr_image_input.h"

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <dlfcn.h>
#include <stdexcept>
#include <string>
#include <sys/mman.h>
#include <unistd.h>
#include <vector>

namespace {

constexpr std::size_t kResultBytes = 96;
constexpr std::size_t kScratchBytes = 0x18000;
constexpr std::size_t kDatabaseSlotBytes = 0x5a900;
constexpr std::size_t kDiagnosticBytes = 512;
constexpr std::uint32_t kWidth = 160;
constexpr std::uint32_t kHeight = 120;

class GuardedBuffer final {
public:
    explicit GuardedBuffer(std::size_t bytes) : size_(bytes) {
        const long page = sysconf(_SC_PAGESIZE);
        if (page <= 0 || bytes == 0 || bytes % 16 != 0 || bytes > 1024 * 1024) {
            throw std::runtime_error("invalid guarded allocation");
        }
        page_ = static_cast<std::size_t>(page);
        usable_ = ((bytes + 32 + page_ - 1) / page_) * page_;
        mapped_ = usable_ + page_ * 2;
        mapping_ = mmap(nullptr, mapped_, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
        if (mapping_ == MAP_FAILED) throw std::runtime_error("mmap failed");
        begin_ = static_cast<std::uint8_t*>(mapping_) + page_;
        if (mprotect(begin_, usable_, PROT_READ | PROT_WRITE) != 0) {
            munmap(mapping_, mapped_);
            throw std::runtime_error("mprotect failed");
        }
        std::memset(begin_, 0xa5, usable_);
        data_ = begin_ + usable_ - bytes - 16;
        std::memset(data_, 0, bytes);
    }
    ~GuardedBuffer() { munmap(mapping_, mapped_); }
    GuardedBuffer(const GuardedBuffer&) = delete;
    GuardedBuffer& operator=(const GuardedBuffer&) = delete;
    std::uint8_t* data() noexcept { return data_; }
    std::size_t size() const noexcept { return size_; }
    bool Intact() const noexcept {
        return std::all_of(begin_, data_, [](std::uint8_t value) { return value == 0xa5; }) &&
               std::all_of(data_ + size_, begin_ + usable_,
                           [](std::uint8_t value) { return value == 0xa5; });
    }
    void ReadOnly() {
        if (mprotect(begin_, usable_, PROT_READ) != 0) throw std::runtime_error("read-only input failed");
    }
private:
    void* mapping_ = MAP_FAILED;
    std::uint8_t* begin_ = nullptr;
    std::uint8_t* data_ = nullptr;
    std::size_t size_ = 0;
    std::size_t page_ = 0;
    std::size_t usable_ = 0;
    std::size_t mapped_ = 0;
};

struct ObservedDiagnostic {
    std::uint8_t* bytes;
    std::int32_t capacity;
    std::int32_t flag;
};
static_assert(sizeof(ObservedDiagnostic) == 16);
static_assert(offsetof(ObservedDiagnostic, capacity) == 8);
static_assert(offsetof(ObservedDiagnostic, flag) == 12);

face_cpu::Yuv420FrameView BlankView(std::vector<std::uint8_t>& y,
                                   std::vector<std::uint8_t>& u,
                                   std::vector<std::uint8_t>& v) {
    return {kWidth, kHeight, 0,
            {y.data(), y.size(), kWidth, 1},
            {u.data(), u.size(), kWidth / 2, 1},
            {v.data(), v.size(), kWidth / 2, 1}};
}

int SelfTest() {
    std::vector<std::uint8_t> y(kWidth * kHeight, 16);
    std::vector<std::uint8_t> u(kWidth * kHeight / 4, 128);
    std::vector<std::uint8_t> v(u.size(), 128);
    face_cpu::SecFrImageInput input;
    if (input.PrepareFrame(BlankView(y, u, v)) != face_cpu::FrameError::None) return 2;
    auto image = input.MakeDescriptor();
    if (image.width != 160 || image.height != 120 || image.row_stride != 160 ||
        image.allocated_y_rows != 120 || image.layout != 0 || input.byte_size() != 28800) return 3;
    if (!std::all_of(image.pixels, image.pixels + y.size(), [](std::uint8_t value) { return value == 16; }) ||
        !std::all_of(image.pixels + y.size(), image.pixels + input.byte_size(),
                     [](std::uint8_t value) { return value == 128; })) return 4;
    image.rotation_degrees = 270;
    if (input.MakeDescriptor().rotation_degrees != 0) return 5;
    for (std::size_t size : {kResultBytes, kScratchBytes, kDatabaseSlotBytes,
                            kDiagnosticBytes, std::size_t{28800}}) {
        GuardedBuffer buffer(size);
        std::memset(buffer.data(), 0x37, buffer.size());
        if (!buffer.Intact() || reinterpret_cast<std::uintptr_t>(buffer.data()) % 16 != 0) return 6;
        buffer.data()[-1] = 0;
        if (buffer.Intact()) return 8;
        buffer.data()[-1] = 0xa5;
        buffer.data()[buffer.size()] = 0;
        if (buffer.Intact()) return 9;
        buffer.data()[buffer.size()] = 0xa5;
        buffer.ReadOnly();
        if (!buffer.Intact()) return 7;
    }
    std::puts("synthetic frame-to-descriptor and guarded-buffer self-test passed; no donor loaded");
    return 0;
}

// Register positions/observed extents from immutable blob 692b2161 at
// sec_face_detect 0x29dabc. x1 is overwritten before read. Mode 1 and count 1
// exercise the observed enrollment-like detector branch. This inferred call
// is confined to a disposable runner process and is NOT a production ABI.
using ObservedDetect = int (*)(void*, void*, std::int32_t, void*, std::int32_t,
                               void*, void*, void*);

[[maybe_unused]] int Probe(const char* library_path, std::uint8_t luma) {
    std::vector<std::uint8_t> y(kWidth * kHeight, luma);
    std::vector<std::uint8_t> u(kWidth * kHeight / 4, 128);
    std::vector<std::uint8_t> v(u.size(), 128);
    face_cpu::SecFrImageInput input;
    if (input.PrepareFrame(BlankView(y, u, v)) != face_cpu::FrameError::None) return 10;
    auto image = input.MakeDescriptor();
    GuardedBuffer pixels(input.byte_size()), result(kResultBytes), scratch(kScratchBytes);
    GuardedBuffer database(kDatabaseSlotBytes), diagnostic(kDiagnosticBytes);
    GuardedBuffer image_storage(sizeof(image)), diagnostic_storage(sizeof(ObservedDiagnostic));
    std::memcpy(pixels.data(), image.pixels, pixels.size());
    pixels.ReadOnly();
    image.pixels = pixels.data();
    std::memcpy(image_storage.data(), &image, sizeof(image));
    const ObservedDiagnostic diagnostic_view{diagnostic.data(), 512, 0};
    std::memcpy(diagnostic_storage.data(), &diagnostic_view, sizeof(diagnostic_view));
    // Synthetic zero slot used only to satisfy the observed non-null detector
    // argument. It is not enrolled, persisted, passed to verify or exported.
    void* library = dlopen(library_path, RTLD_NOW | RTLD_LOCAL);
    if (library == nullptr) { std::fprintf(stderr, "loader: %s\n", dlerror()); return 11; }
    auto create = reinterpret_cast<int (*)(void)>(dlsym(library, "sec_face_create"));
    auto destroy = reinterpret_cast<void (*)(void)>(dlsym(library, "sec_face_destroy"));
    auto detect = reinterpret_cast<ObservedDetect>(dlsym(library, "sec_face_detect"));
    if (!create || !destroy || !detect) { dlclose(library); return 12; }
    alarm(45);
    const int created = create();
    if (created != 0) {
        std::fprintf(stderr, "create returned %d\n", created);
        dlclose(library);
        return 13;
    }
    const int status = detect(image_storage.data(), nullptr, 1, database.data(), 1,
                              result.data(), scratch.data(), diagnostic_storage.data());
    destroy();
    dlclose(library);
    alarm(0);
    const bool intact = pixels.Intact() && result.Intact() && scratch.Intact() &&
                        database.Intact() && diagnostic.Intact() && image_storage.Intact() &&
                        diagnostic_storage.Intact();
    const bool rectangle_nonzero = std::any_of(result.data(), result.data() + 16,
                                              [](std::uint8_t value) { return value != 0; });
    std::printf("{\"frameNormalized\":true,\"createReturn\":0,\"detectorCallCompleted\":true,"
                "\"detectorReturn\":%d,\"rectangleNonzero\":%s,\"canariesIntact\":%s,"
                "\"destroyCalled\":true,\"width\":160,\"height\":120,\"pixelBytes\":28800,"
                "\"luma\":%u}\n", status, rectangle_nonzero ? "true" : "false",
                intact ? "true" : "false", static_cast<unsigned>(luma));
    return intact && !rectangle_nonzero ? 0 : 14;
}

}  // namespace

int main(int argc, char** argv) {
    try {
        if (argc == 2 && std::string(argv[1]) == "--self-test") return SelfTest();
#if defined(__ANDROID__) || !defined(__linux__) || !defined(__aarch64__)
        (void)argv;
        std::fputs("Native donor execution is restricted to the emulated Linux runner\n", stderr);
        return 20;
#else
        const char* actions = std::getenv("GITHUB_ACTIONS");
        if (argc != 3 || actions == nullptr || std::string(actions) != "true" ||
            (std::string(argv[2]) != "16" && std::string(argv[2]) != "128")) return 21;
        return Probe(argv[1], static_cast<std::uint8_t>(std::strtoul(argv[2], nullptr, 10)));
#endif
    } catch (const std::exception& error) {
        std::fprintf(stderr, "frame probe: %s\n", error.what());
        return 22;
    }
}
