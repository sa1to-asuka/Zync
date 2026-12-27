#include "../include/spektrafilm/engine.hpp"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <stdexcept>

using namespace spektrafilm;

static void check(bool condition, const char* message) {
    if (!condition) throw std::runtime_error(message);
}

static float difference(const Image& a, const Image& b) {
    float peak = 0;
    for (size_t i = 0; i < a.rgb.size(); ++i) {
        check(std::isfinite(a.rgb[i]) && std::isfinite(b.rgb[i]), "non-finite output");
        peak = std::max(peak, std::abs(a.rgb[i] - b.rgb[i]));
    }
    return peak;
}

int main(int argc, char** argv) try {
    if (argc != 2) return 2;
    Engine engine(argv[1]);
    Settings s;
    s.pixelSizeUm = 6;
    s.halation = s.dirCouplers = false;
    s.glarePercent = 0.03f;
    s.unsharpAmount = 0.7f;
    Image frame(97, 29, 0.18f);
    for (int y = 0; y < frame.height; ++y) {
        frame.at(48, y) = {1.f, 0.9f, 0.8f};
        frame.at(49, y) = {0, 0, 0};
    }
    const auto full = engine.render(frame, s);
    check(difference(full, engine.render(frame, s)) == 0, "unstable grain");
    Image tile(65, frame.height);
    s.grainOffsetX = 32;
    for (int y = 0; y < tile.height; ++y)
        for (int x = 0; x < tile.width; ++x) tile.at(x, y) = frame.at(x + 32, y);
    const auto cropped = engine.render(tile, s);
    for (int y = 0; y < tile.height; ++y)
        for (int x = 16; x < tile.width; ++x)
            for (int c = 0; c < 3; ++c)
                check(std::abs(cropped.at(x, y)[c] - full.at(x + 32, y)[c]) < 1e-5f,
                      "grain or glare discontinuity");
    s.grainOffsetX = 0;
    s.intensity = 0;
    const auto original = engine.render(frame, s);
    s.intensity = 0.5f;
    const auto half = engine.render(frame, s);
    for (size_t i = 0; i < half.rgb.size(); ++i)
        check(std::abs(half.rgb[i] - 0.5f * (original.rgb[i] + full.rgb[i])) < 1e-6f,
              "linear input intensity");

    s.intensity = 1;
    s.grain = false;
    s.glarePercent = s.unsharpAmount = 0;
    const auto clean = engine.render(frame, s);
    const Image gray(97, 29, 0.18f);
    const auto flat = engine.render(gray, s);
    for (int family = 0; family < 4; ++family) {
        s.diffusionFamily = family;
        s.cameraDiffusion = 1;
        s.enlargerDiffusion = 0;
        check(difference(clean, engine.render(frame, s)) > 0.001f, "camera diffusion");
        s.enlargerDiffusion = 1;
        const float drift = difference(flat, engine.render(gray, s));
        std::printf("family %d flat-field drift %.7f\n", family, drift);
        check(drift < 0.002f, "flat-field energy drift");
        s.cameraDiffusion = 0;
        check(difference(clean, engine.render(frame, s)) > 0.001f, "enlarger diffusion");
    }
    s.scanFilm = true;
    s.stockId = "fujifilm_velvia_100";
    const auto slide = engine.render(frame, s);
    s.printExposureEv = 2;
    s.glarePercent = 1;
    s.enlargerDiffusion = 0;
    check(difference(slide, engine.render(frame, s)) == 0, "print settings leaked into scan");
    std::puts("optics passed");
    return 0;
} catch (const std::exception& error) {
    std::fprintf(stderr, "%s\n", error.what());
    return 1;
}
