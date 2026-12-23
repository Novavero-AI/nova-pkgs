#include <cstdio>
#include <pugixml.hpp>

int main() {
  pugi::xml_document doc;
  if (!doc.load_string("<a><b n='1'/><b n='42'/></a>")) return 1;
  std::printf("pugixml reads %lld\n", doc.select_node("/a/b[2]").node().attribute("n").as_llong());
}
