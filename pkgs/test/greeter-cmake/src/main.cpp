#include <iostream>
#include <string_view>

extern "C" {
#include <greet.h>
}

int main()
{
    std::string_view greeting = greet();
    std::cout << greeting << '\n';
    return 0;
}
