#include <SDL3/SDL_rect.h>
#include <benchmark/benchmark.h>

#include "common/visibility.hpp"

namespace {

// Vary the sprite's x coordinate to measure full, partial and zero overlap.
void BM_ClipSprite(benchmark::State& state) {
  const SDL_Rect viewport{.x = 0, .y = 0, .w = 400, .h = 400};
  const SDL_Rect sprite{
    .x = static_cast<int>(state.range(0)),
    .y = 100,
    .w = 32,
    .h = 32,
  };
  for ([[maybe_unused]] const auto iteration : state) {
    SDL_Rect visible{};
    bool hit = SDL_GetRectIntersection(&viewport, &sprite, &visible);
    benchmark::DoNotOptimize(hit);
    benchmark::DoNotOptimize(visible);
  }
}

BENCHMARK(BM_ClipSprite)->Arg(100)->Arg(390)->Arg(400);

void BM_VisiblePixels(benchmark::State& state) {
  const SDL_Rect viewport{.x = 0, .y = 0, .w = 400, .h = 400};
  const SDL_Rect sprite{
    .x = static_cast<int>(state.range(0)),
    .y = 100,
    .w = 32,
    .h = 32,
  };
  for ([[maybe_unused]] const auto iteration : state) {
    auto pixels = sample::VisiblePixels(viewport, sprite);
    benchmark::DoNotOptimize(pixels);
  }
}

BENCHMARK(BM_VisiblePixels)->Arg(100)->Arg(390)->Arg(400);

}  // namespace
