// Keep all native pointers in a single WASM instance. Only the bundled Denia
// moc is accepted. The GPU buffers are static except positions and opacities.
#include <stdint.h>
#include <string.h>
#define PSM_NO_STDIO
#define PURISM_CORE_STATIC
#define PURISM_CORE_IMPLEMENTATION
#include "../ThirdParty/Purism/PurismCoreBundle.h"

#define EXPORT(name) __attribute__((export_name(#name)))
#define MAX_VERTICES 65535
#define MAX_INDICES (6 * MAX_VERTICES)
#define MAX_DRAWABLES 200
static _Alignas(64) uint8_t mocBytes[12<<20], modelBytes[12<<20];
static csmModel *rig;
static csmVector2 uv[MAX_VERTICES], positions[MAX_VERTICES];
static uint16_t indices[MAX_INDICES];
static int layers[MAX_DRAWABLES][6]; // startVertex, indexOffset, count, page, order, mask
static int vertices, triangles, count;

EXPORT(input) void *input(void) { return mocBytes; }
EXPORT(load) int load(unsigned length) {
    if (rig || length > sizeof mocBytes || length < 1984 ||
        !csmHasMocConsistency(mocBytes, length)) return 0;
    csmMoc *moc = csmReviveMocInPlace(mocBytes, length);
    if (!moc) return 0;
    unsigned size = csmGetSizeofModel(moc);
    if (!size || size > sizeof modelBytes) return 0;
    rig = csmInitializeModelInPlace(moc, modelBytes, size);
    if (!rig || csmGetParameterCount(rig) != 53) return 0;
    csmUpdateModel(rig);
    count = csmGetDrawableCount(rig);
    if (count < 1 || count > MAX_DRAWABLES) return 0;
    for (int i = 0; i < count; ++i) {
        int n = csmGetDrawableVertexCounts(rig)[i], k = csmGetDrawableIndexCounts(rig)[i];
        if (n <= 0 || n > MAX_VERTICES - vertices || k <= 0 || k > MAX_INDICES - triangles) return 0;
        int *layer = layers[i];
        layer[0] = vertices;
        layer[1] = triangles;
        layer[2] = k;
        layer[3] = csmGetDrawableTextureIndices(rig)[i];
        layer[4] = csmGetRenderOrders(rig)[i];
        layer[5] = csmGetDrawableMaskCounts(rig)[i] ? csmGetDrawableMasks(rig)[i][0] : -1;
        if ((unsigned)layer[3] > 1 || layer[5] < -1 || layer[5] >= count) return 0;
        memcpy(uv+vertices, csmGetDrawableVertexUvs(rig)[i], n*sizeof(*uv));
        const unsigned short *in = csmGetDrawableIndices(rig)[i];
        for (int j = 0; j < k; ++j) {
            if (in[j] >= n) return 0;
            indices[triangles++] = vertices + in[j];
        }
        vertices += n;
    }
    return count;
}
EXPORT(name) const char *name(int i) { return csmGetParameterIds(rig)[i]; }
EXPORT(values) float *values(void) { return csmGetParameterValues(rig); }
EXPORT(mesh) void *mesh(void) { return layers; }
EXPORT(vertexCount) int vertexCount(void) { return vertices; }
EXPORT(indexCount) int indexCount(void) { return triangles; }
EXPORT(coords) void *coords(void) { return uv; }
EXPORT(points) void *points(void) { return positions; }
EXPORT(elements) void *elements(void) { return indices; }
EXPORT(update) const float *update(void) {
    csmResetDrawableDynamicFlags(rig);
    csmUpdateModel(rig);
    const csmVector2 **v = csmGetDrawableVertexPositions(rig);
    for (int i = 0; i < count; ++i)
        memcpy(positions + layers[i][0], v[i], csmGetDrawableVertexCounts(rig)[i]*sizeof(*v[i]));
    return csmGetDrawableOpacities(rig);
}
