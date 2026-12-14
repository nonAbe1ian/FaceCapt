// Each renderer has an isolated WebAssembly memory. Pointers never refer to
// host memory. Validate model-provided counts before flattening the buffers.
#include <stdint.h>
#include <string.h>
#define PSM_NO_STDIO
#define PURISM_CORE_STATIC
#define PURISM_CORE_IMPLEMENTATION
#include "../ThirdParty/Purism/PurismCoreBundle.h"

#define EXPORT(name) __attribute__((export_name(#name)))
#define MAX_VERTICES 524288
#define MAX_INDICES (6 * MAX_VERTICES)
#define MAX_DRAWABLES 4096
static _Alignas(64) uint8_t mocBytes[64<<20], modelBytes[128<<20];
static csmModel *rig;
static csmVector2 uv[MAX_VERTICES], positions[MAX_VERTICES];
static uint32_t indices[MAX_INDICES];
static int layers[MAX_DRAWABLES][6]; // first vertex, index offset, size, texture, flags, mask count
static int vertices, triangles, count;

EXPORT(input) void *input(void) {return mocBytes;}
EXPORT(load) int load(unsigned length,int pages) {
    if (rig || length>sizeof mocBytes || length<1984 || pages<1 || pages>16 ||
        !csmHasMocConsistency(mocBytes,length)) return 0;
    csmMoc *moc=csmReviveMocInPlace(mocBytes,length);
    if (!moc) return 0;
    unsigned size=csmGetSizeofModel(moc);
    if (!size || size>sizeof modelBytes) return 0;
    rig=csmInitializeModelInPlace(moc,modelBytes,size);
    if (!rig || csmGetParameterCount(rig)<0 || csmGetParameterCount(rig)>4096) return 0;
    if (csmGetOffscreenCount(rig)) return -1;
    csmUpdateModel(rig);
    count=csmGetDrawableCount(rig);
    if (csmGetLastError(rig) || count<1 || count>MAX_DRAWABLES) return 0;
    for (int i=0;i<count;++i) {
        int n=csmGetDrawableVertexCounts(rig)[i],k=csmGetDrawableIndexCounts(rig)[i];
        if (n<0 || n>MAX_VERTICES-vertices || k<0 || k>MAX_INDICES-triangles || k%3) return 0;
        int *layer=layers[i];
        layer[0]=vertices; layer[1]=triangles; layer[2]=k;
        layer[3]=csmGetDrawableTextureIndices(rig)[i];
        layer[4]=csmGetDrawableConstantFlags(rig)[i];
        layer[5]=csmGetDrawableMaskCounts(rig)[i];
        if (layer[3]<0 || layer[3]>=pages || (unsigned)layer[5]>64) return 0;
        for (int m=0;m<layer[5];++m)
            if ((unsigned)csmGetDrawableMasks(rig)[i][m]>=(unsigned)count) return 0;
        if (n) memcpy(uv+vertices,csmGetDrawableVertexUvs(rig)[i],n*sizeof(*uv));
        const unsigned short *in=csmGetDrawableIndices(rig)[i];
        for (int j=0;j<k;++j) {
            if (in[j]>=n) return 0;
            indices[triangles++]=vertices+in[j];
        }
        vertices+=n;
    }
    return triangles ? count:0;
}
EXPORT(parameterCount) int parameterCount(void) {return csmGetParameterCount(rig);}
EXPORT(name) const char *name(int i) {return csmGetParameterIds(rig)[i];}
EXPORT(values) float *values(void) {return csmGetParameterValues(rig);}
EXPORT(low) const float *low(void) {return csmGetParameterMinimumValues(rig);}
EXPORT(high) const float *high(void) {return csmGetParameterMaximumValues(rig);}
EXPORT(defaults) const float *defaults(void) {return csmGetParameterDefaultValues(rig);}
EXPORT(mesh) void *mesh(void) {return layers;}
EXPORT(order) const int *order(void) {return csmGetRenderOrders(rig);}
EXPORT(masks) const int *masks(int i) {return csmGetDrawableMasks(rig)[i];}
EXPORT(multiply) const csmVector4 *multiply(void) {return csmGetDrawableMultiplyColors(rig);}
EXPORT(screenColors) const csmVector4 *screenColors(void) {return csmGetDrawableScreenColors(rig);}
EXPORT(vertexCount) int vertexCount(void) {return vertices;}
EXPORT(indexCount) int indexCount(void) {return triangles;}
EXPORT(coords) void *coords(void) {return uv;}
EXPORT(points) void *points(void) {return positions;}
EXPORT(elements) void *elements(void) {return indices;}
EXPORT(update) const float *update(void) {
    csmResetDrawableDynamicFlags(rig);
    csmUpdateModel(rig);
    const csmVector2 **v=csmGetDrawableVertexPositions(rig);
    for (int i=0;i<count;++i) {
        int n=csmGetDrawableVertexCounts(rig)[i];
        if (n) memcpy(positions+layers[i][0],v[i],n*sizeof(*v[i]));
    }
    return csmGetDrawableOpacities(rig);
}
