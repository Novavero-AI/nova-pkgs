/* Reads a JSON text, and writes one of its values back as JSON.  */
#include <iostream>
#include <nlohmann/json.hpp>

int
main ()
{
  nlohmann::json values = nlohmann::json::parse ("[1, 2.5, null]");

  std::cout << "nlohmann_json " << NLOHMANN_JSON_VERSION_MAJOR << '.' << NLOHMANN_JSON_VERSION_MINOR
            << '.' << NLOHMANN_JSON_VERSION_PATCH << ", " << values.size () << " values, the second "
            << values[1] << '\n';
  return 0;
}
