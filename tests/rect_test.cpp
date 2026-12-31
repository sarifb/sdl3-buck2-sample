#include <SDL3/SDL_rect.h>
#include <gtest/gtest.h>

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
