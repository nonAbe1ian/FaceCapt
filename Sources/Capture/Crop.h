#pragma once
#include <CoreVideo/CoreVideo.h>
#include <stdbool.h>

/// Sample just the rotated 256x256 face region into a reused model input.
/// Coordinates are top-left, measured at pixel edges. No image leaves this call.
bool FCExtractRegion(CVPixelBufferRef source, CVPixelBufferRef target,
                     double centerX, double centerY, double side, double radians);
