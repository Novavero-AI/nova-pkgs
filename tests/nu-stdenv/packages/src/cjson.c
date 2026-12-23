#include <cJSON.h>
#include <stdio.h>

int main(void) {
  cJSON *root = cJSON_Parse("{\"list\": [1, {\"answer\": 42}]}");
  cJSON *item = cJSON_GetArrayItem(cJSON_GetObjectItem(root, "list"), 1);
  printf("cjson reads %d\n", cJSON_GetObjectItem(item, "answer")->valueint);
  cJSON_Delete(root);
  return 0;
}
