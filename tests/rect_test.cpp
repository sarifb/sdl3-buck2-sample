#include <SDL3/SDL_rect.h>
#include <gtest/gtest.h>

#include "common/visibility.hpp"

TEST(Rectangle, ClipsSpriteToViewport) {
  const SDL_Rect viewport{.x = 0, .y = 0, .w = 400, .h = 400};
  const SDL_Rect sprite{.x = -10, .y = 390, .w = 32, .h = 32};
  SDL_Rect visible{};

  ASSERT_TRUE(SDL_GetRectIntersection(&viewport, &sprite, &visible));
  EXPECT_EQ(visible.x, 0);
  EXPECT_EQ(visible.y, 390);
  EXPECT_EQ(visible.w, 22);
  EXPECT_EQ(visible.h, 10);
}

TEST(Rectangle, TouchingEdgesDoNotOverlap) {
  const SDL_Rect left{.x = 0, .y = 0, .w = 32, .h = 32};
  const SDL_Rect right{.x = 32, .y = 0, .w = 32, .h = 32};

  EXPECT_FALSE(SDL_HasRectIntersection(&left, &right));
}

TEST(VisiblePixels, CountsOnlyThePartInsideTheViewport) {
  const SDL_Rect viewport{.x = 0, .y = 0, .w = 400, .h = 400};
  constexpr int size = 32;
  constexpr int overlap = 10;
  SDL_Rect sprite{.x = 0, .y = 0, .w = size, .h = size};

  EXPECT_EQ(sample::VisiblePixels(viewport, sprite), size * size);
  sprite.x = viewport.w - overlap;
  EXPECT_EQ(sample::VisiblePixels(viewport, sprite), overlap * size);
  sprite.x = viewport.w;
  EXPECT_EQ(sample::VisiblePixels(viewport, sprite), 0U);
}
