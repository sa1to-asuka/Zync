// Run with a C++17 host compiler and a directory containing the Android NDK jni.h.
#include "../../android/app/src/main/cpp/retouch_jni.cpp"
#include <cstdlib>
#include <iostream>

namespace {
using Points = std::vector<float>;

void require(bool passed, const char* description) {
    if (!passed) {
        std::cerr << description << '\n';
        std::exit(1);
    }
}

Points ellipse(float x, float y, float rx, float ry) {
    Points points;
    for (int i = 0; i < 36; ++i) {
        const float angle = 6.283185307f * i / 36;
        points.push_back(x + rx * std::cos(angle));
        points.push_back(y + ry * std::sin(angle));
    }
    return points;
}

Points pack(const std::vector<Points>& polygons) {
    Points packed{static_cast<float>(polygons.size())};
    for (const auto& polygon : polygons) {
        packed.push_back(static_cast<float>(polygon.size() / 2));
        packed.insert(packed.end(), polygon.begin(), polygon.end());
    }
    return packed;
}
}

int main() {
    constexpr int w = 900, h = 560;
    auto at = [](int x, int y) { return (static_cast<size_t>(y) * w + x) * 4; };
    std::vector<uint8_t> source(static_cast<size_t>(w) * h * 4);
    for (int y = 0; y < h; ++y) {
        for (int x = 0; x < w; ++x) {
            const int shade = x < 620 ? 139 : 62;
            const int texture = ((x + y) % 2) * 9;
            const int mottling = static_cast<int>(8 * std::sin(x * .09f));
            const int v = shade + texture + mottling;
            source[at(x, y)] = v + 17;
            source[at(x, y) + 1] = v;
            source[at(x, y) + 2] = v - 9;
            source[at(x, y) + 3] = 255;
        }
    }
    for (int y = 105; y < 159; ++y) {
        for (int x = 375; x < 377; ++x) {
            for (int c = 0; c < 3; ++c) source[at(x, y) + c] = 22;
        }
    }
    for (int y = 234; y < 247; ++y) {
        for (int x = 130; x < 146; ++x) source[at(x, y)] += 24;
    }
    const Points large = ellipse(.34f, .47f, .30f, .34f);
    const Points small = ellipse(.78f, .48f, .115f, .28f);
    const Points brow = ellipse(.28f, .31f, .05f, .019f);
    const Points eye = ellipse(.28f, .37f, .05f, .025f);
    const Points lips = ellipse(.35f, .57f, .047f, .024f);
    const Points protectedRegions = pack({brow, eye, lips});
    auto run = [&](const Points& faces, SkinStrengths strengths, const Points& strokes = {}) {
        auto output = source;
        applyNaturalSkin(output, w, h, faces, protectedRegions, strengths,
            [&](int x, int y, int count, uint8_t* row) {
                std::memcpy(row, source.data() + at(x, y), count * 4);
            }, strokes);
        return output;
    };

    const SkinStrengths all{1, .65f, .2f, .35f, .7f};
    const auto one = run(pack({large}), all);
    const auto two = run(pack({large, small}), all);
    require(one == run(pack({large, large}), all), "Overlapping masks must not stack");
    require(run(pack({}), all) == source, "No reliable face must be a lossless no-op");
    require(run(pack({large, small}), {0, 0, 0, 0, 0}) == source, "Zero strength must be a lossless no-op");
    for (int y = 0; y < h; ++y) {
        for (int x = 0; x < w; ++x) {
            const float nx = (x + .5f) / w, ny = (y + .5f) / h;
            auto inside = [&](const Points& polygon) {
                return pointInPolygon(nx, ny, polygon.data(), static_cast<int>(polygon.size() / 2));
            };
            if ((!inside(large) && !inside(small)) || inside(brow) || inside(eye) || inside(lips)) {
                const size_t p = at(x, y);
                require(std::memcmp(two.data() + p, source.data() + p, 4) == 0,
                    "Clothing, background, eyebrows, eyes and lips must be untouched");
            }
        }
    }
    require(two[at(714, 267) + 1] > source[at(714, 267) + 1], "Retouch must lift the darker face");
    require(two[at(375, 125)] == source[at(375, 125)], "A thin dark strand must be preserved");
    const auto textureOnly = run(pack({large}), {1, 0, 0, 0, 0});
    require(textureOnly[at(121, 275) + 1] != source[at(121, 275) + 1], "Mid-band mottling must change");
    const int poreContrast = textureOnly[at(121, 275) + 1] - textureOnly[at(121, 276) + 1];
    require(std::abs(poreContrast) >= 7, "Most of the fine texture contrast must remain");
    const auto blemishes = run(pack({large}), {0, 0, 0, 0, 0, 1});
    require(blemishes[at(138, 240)] < source[at(138, 240)], "Blemish fade must reduce local excess red");
    require(blemishes[at(32, 491)] == source[at(32, 491)], "Blemish-only mode must leave the background untouched");
    const Points protectStroke = {0, .05f, 2, .139f, .45f, .25f, .45f};
    const auto protectedSkin = run(pack({large, small}), all, protectStroke);
    for (const int x : {127, 182, 219}) {
        const auto pixel = at(x, 252);
        require(two[pixel + 1] != source[pixel + 1], "Test point must be in active skin");
        require(std::memcmp(protectedSkin.data() + pixel, source.data() + pixel, 4) == 0,
            "A continuous protection stroke must leave the source pixels untouched");
    }
    Points restoredStroke = protectStroke;
    restoredStroke.insert(restoredStroke.end(), {1, .065f, 2, .139f, .45f, .25f, .45f});
    const auto restoredSkin = run(pack({large, small}), all, restoredStroke);
    require(restoredSkin[at(182, 252) + 1] == two[at(182, 252) + 1],
        "Restoring a brush stroke must recover the automatic mask");
    const auto acrossBoundary = run(pack({large, small}), all, {1, .089f, 2, .02f, .4f, .28f, .37f});
    for (const auto pixel : {at(3, 224), at(252, 207)}) {
        require(std::memcmp(acrossBoundary.data() + pixel, source.data() + pixel, 4) == 0,
            "Restore must not expand beyond skin or into a protected feature");
    }
    const auto largePacked = pack({large});
    const auto contours = parsePolys(largePacked.data(), static_cast<int>(largePacked.size()));
    const auto features = parsePolys(protectedRegions.data(), static_cast<int>(protectedRegions.size()));
    auto featherMask = buildSkinMask(w, h, contours, features);
    const size_t feather = static_cast<size_t>(264) * w + 45;
    const float beforeAdd = featherMask[feather].weight;
    correctSkinMask(featherMask, w, h, {1, .03f, 1, 45.5f / w, 264.5f / h});
    require(beforeAdd > 0 && featherMask[feather].weight > beforeAdd,
        "Add skin must strengthen a feathered area within the reliable contour");
    std::cout << "Natural portrait kernel: coverage, dark skin, strand, texture and zero strength passed\n";
}
