#include "common/visibility.hpp"

#include <SDL3/SDL_rect.h>

#include <cstdint>

namespace sample {

auto VisiblePixels(const SDL_Rect& viewport, const SDL_Rect& sprite)
  -> std::uint64_t {
  SDL_Rect visible{};
  if (!SDL_GetRectIntersection(&viewport, &sprite, &visible)) {
    return 0;
  }
  return static_cast<std::uint64_t>(visible.w) *
         static_cast<std::uint64_t>(visible.h);
}

}  // namespace sample
