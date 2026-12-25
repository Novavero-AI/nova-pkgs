#include <algorithm>
#include <compare>
#include <concepts>
#include <condition_variable>
#include <format>
#include <iostream>
#include <memory>
#include <mutex>
#include <ranges>
#include <span>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

template <typename T>
concept Numeric = std::integral<T> || std::floating_point<T>;

template <Numeric T>
constexpr T
twice (T value)
{
  return value + value;
}

consteval int
squared (int n)
{
  return n * n;
}

static_assert (squared (12) == 144);

struct Version
{
  int major;
  int minor;
  int patch;
  auto operator<=> (const Version &) const = default;
};

class Shape
{
public:
  virtual ~Shape () = default;
  virtual std::string name () const = 0;
  virtual int area () const = 0;
};

class Rectangle : public Shape
{
public:
  Rectangle (int w, int h) : width (w), height (h) {}
  std::string name () const override { return "rectangle"; }
  int area () const override { return width * height; }

private:
  int width;
  int height;
};

class Square final : public Rectangle
{
public:
  explicit Square (int side) : Rectangle (side, side) {}
  std::string name () const override { return "square"; }
};

struct Frame
{
  static int live;
  Frame () { ++live; }
  ~Frame () { --live; }
};

int Frame::live = 0;

int
descend (int depth)
{
  Frame frame;
  if (depth == 0)
    throw std::runtime_error ("bottom");
  return descend (depth - 1) + 1;
}

static const std::string greeting ("hello from g++");

int
main ()
{
  std::cout << std::format ("{} {}.{}.{}, C++ {}", greeting, __GNUC__, __GNUC_MINOR__, __GNUC_PATCHLEVEL__, __cplusplus) << std::endl;
  std::cout << std::format ("MinGW-w64 {} for the C library {:#x}", __MINGW64_VERSION_STR, __MSVCRT_VERSION__) << std::endl;

  std::vector<std::unique_ptr<Shape>> shapes;
  shapes.push_back (std::make_unique<Rectangle> (3, 4));
  shapes.push_back (std::make_unique<Square> (5));
  for (const auto &shape : shapes)
    std::cout << std::format ("{} {}", shape->name (), shape->area ()) << std::endl;

  std::vector<int> numbers {5, 3, 9, 1, 7, 4, 6};
  std::string squares;
  for (int square : numbers | std::views::filter ([] (int n) { return n % 2 == 0; }) | std::views::transform ([] (int n) { return n * n; }))
    squares += std::format (" {}", square);
  std::ranges::sort (numbers);
  std::string middle;
  for (int number : std::span<const int> (numbers).subspan (2, 3))
    middle += std::format (" {}", number);
  std::cout << "even squares" << squares << ", middle of sorted" << middle << std::endl;

  Version current {16, 2, 0};
  Version previous {10, 4, 0};
  std::cout << std::format ("twice {} and {}, 16.2.0 after 10.4.0: {}", twice (21), twice (1.25), current > previous) << std::endl;

  std::mutex lock;
  std::condition_variable done;
  int finished = 0;
  int sum = 0;
  {
    std::vector<std::jthread> workers;
    for (int i = 1; i <= 4; ++i)
      workers.emplace_back ([&, i] {
        std::lock_guard guard (lock);
        sum += i * 10;
        ++finished;
        done.notify_one ();
      });
    std::unique_lock waiting (lock);
    done.wait (waiting, [&] { return finished == 4; });
  }
  std::cout << std::format ("4 threads added {}", sum) << std::endl;

  try
    {
      descend (3);
    }
  catch (const std::exception &error)
    {
      std::cout << std::format ("caught {} with {} frames live", error.what (), Frame::live) << std::endl;
    }

  try
    {
      throw Square (2);
    }
  catch (const Shape &shape)
    {
      std::cout << std::format ("caught a {} of area {}", shape.name (), shape.area ()) << std::endl;
    }
  return 0;
}
