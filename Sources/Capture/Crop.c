#include "Crop.h"
#include <math.h>
#include <stdint.h>

static inline int bound(int i, int max) { return i < 0 ? 0 : i > max ? max : i; }
static inline uint8_t byte(int n) { return (uint8_t)bound((n+128)>>8,255); }
static inline int bilinear(const uint8_t *p, int row, int step, int fx, int fy) {
    int k = (256-fx)*p[0] + fx*p[step];
    int l = (256-fx)*p[row] + fx*p[row+step];
    return (k*(256-fy) + l*fy + 32768)>>16;
}

bool FCExtractRegion(CVPixelBufferRef src, CVPixelBufferRef dst, double cx, double cy,
                     double side, double angle) {
    const OSType fmt = CVPixelBufferGetPixelFormatType(src);
    bool rgba = fmt == kCVPixelFormatType_32BGRA;
    bool full = fmt == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange;
    if (!rgba && !full && fmt != kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange) return false;
    if (CVPixelBufferGetPixelFormatType(dst)!=kCVPixelFormatType_32BGRA ||
        CVPixelBufferGetWidth(dst)!=256 || CVPixelBufferGetHeight(dst)!=256) return false;
    int width = (int)CVPixelBufferGetWidth(src), height = (int)CVPixelBufferGetHeight(src);
    if (width<4 || height<4 || width>16384 || height>16384 ||
        !isfinite(cx) || !isfinite(cy) || !isfinite(side) || !isfinite(angle) ||
        side<4 || side>65536 || fabs(cx)>65536 || fabs(cy)>65536) return false;
    if (CVPixelBufferLockBaseAddress(src,kCVPixelBufferLock_ReadOnly)!=kCVReturnSuccess) return false;
    if (CVPixelBufferLockBaseAddress(dst,0)!=kCVReturnSuccess) {
        CVPixelBufferUnlockBaseAddress(src,kCVPixelBufferLock_ReadOnly);
        return false;
    }
    uint8_t *out = CVPixelBufferGetBaseAddress(dst);
    int pitch = (int)CVPixelBufferGetBytesPerRow(dst);
    const uint8_t *y = rgba ? CVPixelBufferGetBaseAddress(src) : CVPixelBufferGetBaseAddressOfPlane(src,0);
    const uint8_t *uv = rgba ? NULL : CVPixelBufferGetBaseAddressOfPlane(src,1);
    int row = (int)(rgba ? CVPixelBufferGetBytesPerRow(src) : CVPixelBufferGetBytesPerRowOfPlane(src,0));
    int uvrow = rgba ? 0 : (int)CVPixelBufferGetBytesPerRowOfPlane(src,1);
    CFTypeRef matrix = CVBufferCopyAttachment(src,kCVImageBufferYCbCrMatrixKey,NULL);
    bool hd = matrix && CFEqual(matrix,kCVImageBufferYCbCrMatrix_ITU_R_709_2);
    if (matrix) CFRelease(matrix);
    int red = full ? (hd?403:359) : (hd?459:409);
    int greenU = full ? (hd?48:88) : (hd?55:100);
    int greenV = full ? (hd?120:183) : (hd?136:208);
    int blue = full ? (hd?475:454) : (hd?541:516);
    // 8-bit fractional pixel coordinates. Advance using 12 extra subpixel
    // bits so the far side of the crop has the same accuracy as the centre.
    const int64_t a=llround(cos(angle)*side*4096), b=llround(sin(angle)*side*4096);
    int64_t x0=llround((cx-0.5)*1048576 - 127.5*(a-b));
    int64_t y0=llround((cy-0.5)*1048576 - 127.5*(a+b));
    for (int j=0;j<256;j++,x0-=b,y0+=a) {
        uint8_t *d=out+j*pitch;
        int64_t px=x0, py=y0;
        for (int i=0;i<256;i++,d+=4,px+=a,py+=b) {
            const int x=bound((int)(px>>12),(width-1)*256-1);
            const int p=bound((int)(py>>12),(height-1)*256-1);
            const int fx=x&255, fy=p&255;
            if (rgba) {
                const uint8_t *q=y+row*(p>>8)+4*(x>>8);
                for(int k=0;k<3;k++) d[k]=bilinear(q+k,row,4,fx,fy);
            } else {
                int l=bilinear(y+row*(p>>8)+(x>>8),row,1,fx,fy);
                int u=bound((x-128)>>1,(width/2-1)*256-1);
                int v=bound((p-128)>>1,(height/2-1)*256-1);
                const uint8_t *chroma=uv+uvrow*(v>>8)+2*(u>>8);
                int cb=bilinear(chroma,uvrow,2,u&255,v&255)-128;
                int cr=bilinear(chroma+1,uvrow,2,u&255,v&255)-128;
                l=full ? l*256 : 298*(l-16);
                d[0]=byte(l+blue*cb);
                d[1]=byte(l-greenU*cb-greenV*cr);
                d[2]=byte(l+red*cr);
            }
            d[3]=255;
        }
    }
    CVPixelBufferUnlockBaseAddress(dst,0);
    CVPixelBufferUnlockBaseAddress(src,kCVPixelBufferLock_ReadOnly);
    return true;
}
