#include "../../Sources/Renderer/Bridge.h"
#include <stdint.h>
void drawTriangles(const csmModel *m, int draw, float scale, float cx, float cy,
                   int w, int h, const uint8_t *atlas, uint8_t *dst, uint8_t *mask, int writesMask);
