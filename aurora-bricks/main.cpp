// Aurora Bricks: a small brick breaker. It plays by itself until you press
// Left, Right or move the mouse. Escape closes it.
//
// aurora-bricks --frames N ends after N frames and prints the score.
#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

namespace {

constexpr float kWidth = 960, kHeight = 600;
constexpr float kPaddleY = kHeight - 46, kPaddleWidth = 140, kPaddleHeight = 14;
constexpr float kPaddleSpeed = 720, kBallSize = 14, kBallSpeed = 430;
constexpr int kColumns = 12, kRows = 6;
constexpr float kBrickTop = 90, kBrickHeight = 24, kGap = 6;
constexpr float kLongestStep = 1.0f / 30;

struct Brick {
  SDL_FRect box;
  SDL_Color color;
};

struct Game {
  std::vector<Brick> bricks;
  SDL_FRect paddle{(kWidth - kPaddleWidth) / 2, kPaddleY, kPaddleWidth, kPaddleHeight};
  SDL_FRect ball{};
  float dx = 0, dy = 0;
  int score = 0;
  bool playsItself = true;
};

SDL_Color aurora(float t) {
  const float green = 0.5f + 0.5f * std::cos(t * 3.0f);
  return {Uint8(90 + 120 * (1 - green)), Uint8(110 + 140 * green), Uint8(170 + 60 * (1 - green)), 255};
}

void serve(Game& game) {
  game.ball = {kWidth / 2, kHeight / 2, kBallSize, kBallSize};
  game.dx = (game.score % 2 ? -0.55f : 0.55f) * kBallSpeed;
  game.dy = 0.83f * kBallSpeed;
}

void fill(Game& game) {
  const float width = (kWidth - kGap * (kColumns + 1)) / kColumns;
  for (int row = 0; row < kRows; ++row)
    for (int column = 0; column < kColumns; ++column)
      game.bricks.push_back({{kGap + column * (width + kGap), kBrickTop + row * (kBrickHeight + kGap), width, kBrickHeight},
                             aurora(row * 0.35f + column * 0.12f)});
}

void step(Game& game, float seconds) {
  const bool* keys = SDL_GetKeyboardState(nullptr);
  const float push = float(keys[SDL_SCANCODE_RIGHT]) - float(keys[SDL_SCANCODE_LEFT]);
  if (push != 0) game.playsItself = false;
  const float middle = game.paddle.x + kPaddleWidth / 2;
  // A ball that comes down on the middle of the paddle would go up and down
  // in one line for ever.
  const float aim = game.ball.x + kBallSize / 2 + 38 * std::sin(game.score * 1.7f + 0.6f);
  const float wish = game.playsItself ? std::clamp((aim - middle) / 12, -1.0f, 1.0f) : push;
  game.paddle.x = std::clamp(game.paddle.x + wish * kPaddleSpeed * seconds, 0.0f, kWidth - kPaddleWidth);

  game.ball.x += game.dx * seconds;
  game.ball.y += game.dy * seconds;
  if (game.ball.x < 0) game.dx = std::abs(game.dx);
  if (game.ball.x > kWidth - kBallSize) game.dx = -std::abs(game.dx);
  if (game.ball.y < 0) game.dy = std::abs(game.dy);
  if (game.ball.y > kHeight) serve(game);

  if (game.dy > 0 && SDL_HasRectIntersectionFloat(&game.ball, &game.paddle)) {
    const float off = (game.ball.x + kBallSize / 2 - game.paddle.x - kPaddleWidth / 2) / (kPaddleWidth / 2);
    const float angle = std::clamp(off, -1.0f, 1.0f) * 1.05f;
    game.dx = std::sin(angle) * kBallSpeed;
    game.dy = -std::cos(angle) * kBallSpeed;
  }
  const auto hit = std::find_if(game.bricks.begin(), game.bricks.end(),
                                [&](const Brick& brick) { return SDL_HasRectIntersectionFloat(&game.ball, &brick.box); });
  if (hit != game.bricks.end()) {
    game.bricks.erase(hit);
    game.dy = -game.dy;
    ++game.score;
    if (game.bricks.empty()) {
      fill(game);
      serve(game);
    }
  }
}

void draw(SDL_Renderer* renderer, const Game& game, float time) {
  SDL_SetRenderDrawColor(renderer, 8, 12, 28, 255);
  SDL_RenderClear(renderer);
  SDL_SetRenderDrawBlendMode(renderer, SDL_BLENDMODE_BLEND);
  for (int x = 0; x < int(kWidth); x += 6) {
    const float wave = std::sin(x * 0.011f + time * 0.6f) + 0.5f * std::sin(x * 0.027f - time * 0.9f);
    const SDL_Color c = aurora(x * 0.004f + time * 0.2f);
    const SDL_FRect curtain{float(x), 180 + 60 * wave, 6, 240};
    SDL_SetRenderDrawColor(renderer, c.r, c.g, c.b, 34);
    SDL_RenderFillRect(renderer, &curtain);
  }
  for (const Brick& brick : game.bricks) {
    SDL_SetRenderDrawColor(renderer, brick.color.r, brick.color.g, brick.color.b, 255);
    SDL_RenderFillRect(renderer, &brick.box);
  }
  SDL_SetRenderDrawColor(renderer, 236, 242, 255, 255);
  SDL_RenderFillRect(renderer, &game.paddle);
  SDL_RenderFillRect(renderer, &game.ball);
  SDL_SetRenderScale(renderer, 2, 2);
  SDL_RenderDebugTextFormat(renderer, 8, 10, "SCORE %d", game.score);
  if (game.playsItself) SDL_RenderDebugText(renderer, 8, 24, "LEFT / RIGHT TO PLAY");
  SDL_SetRenderScale(renderer, 1, 1);
  SDL_RenderPresent(renderer);
}

}  // namespace

int main(int argc, char* argv[]) {
  const long last = argc == 3 && std::strcmp(argv[1], "--frames") == 0 ? std::strtol(argv[2], nullptr, 10) : 0;
  SDL_Window* window = nullptr;
  SDL_Renderer* renderer = nullptr;
  if (!SDL_Init(SDL_INIT_VIDEO) || !SDL_CreateWindowAndRenderer("Aurora Bricks", int(kWidth), int(kHeight), 0, &window, &renderer)) {
    SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_ERROR, "Aurora Bricks", SDL_GetError(), nullptr);
    return 1;
  }
  SDL_SetRenderVSync(renderer, 1);

  Game game;
  fill(game);
  serve(game);
  Uint64 before = SDL_GetTicksNS();
  for (long frame = 0; last == 0 || frame < last; ++frame) {
    for (SDL_Event event; SDL_PollEvent(&event);) {
      if (event.type == SDL_EVENT_QUIT || (event.type == SDL_EVENT_KEY_DOWN && event.key.key == SDLK_ESCAPE)) {
        SDL_Quit();
        return 0;
      }
      if (event.type == SDL_EVENT_MOUSE_MOTION && event.motion.xrel != 0) {
        game.playsItself = false;
        game.paddle.x = std::clamp(event.motion.x - kPaddleWidth / 2, 0.0f, kWidth - kPaddleWidth);
      }
    }
    const Uint64 now = SDL_GetTicksNS();
    const float passed = std::min(float(now - before) / SDL_NS_PER_SECOND, kLongestStep);
    before = now;
    step(game, last == 0 ? passed : 1.0f / 60);
    draw(renderer, game, float(now) / SDL_NS_PER_SECOND);
  }
  std::printf("%s, score %d after %ld frames\n", SDL_GetRendererName(renderer), game.score, last);
  SDL_Quit();
  return 0;
}
