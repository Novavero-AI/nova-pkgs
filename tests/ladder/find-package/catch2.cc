/* A test Catch2's own main runs.  */
#include <catch2/catch_test_macros.hpp>

TEST_CASE ("a sum")
{
  REQUIRE (1 + 1 == 2);
}
