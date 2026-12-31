#pragma once

#include <SDL3/SDL_rect.h>

#include <cstdint>

namespace sample {

// Count the pixels of a sprite that fall inside the viewport.
auto VisiblePixels(const SDL_Rect& viewport, const SDL_Rect& sprite)
  -> std::uint64_t;

}  // namespace sample
