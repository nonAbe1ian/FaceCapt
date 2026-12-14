// Deterministic reference rasterizer for the test suite and layered art export.
// The live application renders with Metal; this file is not linked into the app.
#include "Offline.h"
#include <math.h>
#include <stdbool.h>
typedef float float2 __attribute__((ext_vector_type(2)));
typedef float float4 __attribute__((ext_vector_type(4)));
typedef uint8_t byte4 __attribute__((ext_vector_type(4)));
static inline float edge(float2 u, float2 v) {return u.x*v.y-u.y*v.x;}
static inline float triangleMin(float u,float v,float w) { return fminf(u,fminf(v,w)); }
static inline float triangleMax(float u,float v,float w) { return fmaxf(u,fmaxf(v,w)); }
static inline float4 tap(const byte4 *p){ return __builtin_convertvector(*p,float4); }
static inline float4 sampleAtlas(const byte4 *atlas,float2 p){
    int x=(int)p.x,y=(int)p.y;
    if((unsigned)x>=2047 || (unsigned)y>=2047)return 0;
    const byte4 *t=atlas+2048*y+x;
    float h=p.x-x, v=p.y-y;
    return ((1-h)*tap(t)+h*tap(t+1))*(1-v) + ((1-h)*tap(t+2048)+h*tap(t+2049))*v;
}
void drawTriangles(const csmModel *m,int draw,float scale,float cx,float cy,
                   int w,int h,const uint8_t *atlas,uint8_t *dst,uint8_t *mask,int writesMask){
    const csmVector2 *pos=csmGetDrawableVertexPositions(m)[draw];
    const csmVector2 *tex=csmGetDrawableVertexUvs(m)[draw];
    const unsigned short *ind=csmGetDrawableIndices(m)[draw];
    int count=csmGetDrawableIndexCounts(m)[draw];
    bool clipped=csmGetDrawableMaskCounts(m)[draw]>0;
    const unsigned char target = clipped ? (unsigned char)(1+*csmGetDrawableMasks(m)[draw]) : 0;
    float opacity=csmGetDrawableOpacities(m)[draw];
    if(opacity<.0001)return;
    for(int j=0;j<count;j+=3){
        float2 vs[3], uv[3];
        for(int k=0;k<3;k++){
            int vi=ind[j+k];
            vs[k]=(float2){pos[vi].X*scale+cx,-pos[vi].Y*scale+cy};
            uv[k]=(float2){tex[vi].X*2048-.5f,(1-tex[vi].Y)*2048-.5f};
        }
        float2 ab=vs[1]-vs[0],ac=vs[2]-vs[0];
        float denom=edge(ab,ac);
        if(fabsf(denom)<1e-5f)continue;
        int minx=fmaxf(0,triangleMin(vs[0].x,vs[1].x,vs[2].x));
        int miny=fmaxf(0,triangleMin(vs[0].y,vs[1].y,vs[2].y));
        int maxx=fminf(w-1,triangleMax(vs[0].x,vs[1].x,vs[2].x));
        int maxy=fminf(h-1,triangleMax(vs[0].y,vs[1].y,vs[2].y));
        for(int y=miny;y<=maxy;y++)for(int x=minx;x<=maxx;x++){
            float2 ap=(float2){x+.50023f,y+.50132f}-vs[0];
            float b=edge(ap,ac)/denom,c=edge(ab,ap)/denom;
            if(b<0 || c<0 || b+c>1)continue;
            int pi=y*w+x;
            if(clipped && mask[4*pi+1]!=target)continue;
            float4 src=sampleAtlas((const byte4 *)atlas, uv[0]+b*(uv[1]-uv[0])+c*(uv[2]-uv[0]))*opacity;
            if(src.w<0.5)continue;
            if(writesMask){mask[4*pi]=(uint8_t)(src.w+.5f);mask[4*pi+1]=(unsigned char)(draw+1);}
            if(clipped)src*=mask[4*pi]/255.0f;
            byte4 *pixel=(byte4 *)dst+pi;
            float4 color=src+tap(pixel)*(1-src.w/255);
            *pixel=__builtin_convertvector(color+0.5f,byte4);
        }
    }
}
