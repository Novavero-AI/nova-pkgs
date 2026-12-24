/* Turns the point (1, 0, 0) a quarter round the z axis and moves it by
   (1, 2, 3).  */
#include <glm/glm.hpp>
#include <glm/gtc/matrix_transform.hpp>
#include <cstdio>

int
main ()
{
  glm::mat4 moved = glm::translate (glm::mat4 (1.0f), glm::vec3 (1, 2, 3));
  glm::mat4 turned = glm::rotate (moved, glm::radians (90.0f), glm::vec3 (0, 0, 1));
  glm::vec4 point = turned * glm::vec4 (1, 0, 0, 1);

  std::printf ("GLM %d.%d.%d, (%.0f, %.0f, %.0f)\n", GLM_VERSION_MAJOR, GLM_VERSION_MINOR,
               GLM_VERSION_PATCH, point.x, point.y, point.z);
  return 0;
}
