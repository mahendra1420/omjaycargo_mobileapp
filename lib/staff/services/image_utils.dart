// lib/services/image_utils.dart
//
// Helpers to bake JPEG EXIF orientation before passing images to
// FaceVerification (whose preprocessForModel crops upright ML Kit boxes against
// raw decoded pixels), and to convert live NV21/BGRA8888 frames to upright JPEGs.

import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Snapshot of a live camera frame captured for ML Kit liveness & identity checks.
class LiveFrame {
  final Uint8List bytes;
  final int width;
  final int height;
  final int bytesPerRow;
  final int rotationDegrees;
  final bool isAndroidNv21;

  const LiveFrame({
    required this.bytes,
    required this.width,
    required this.height,
    required this.bytesPerRow,
    required this.rotationDegrees,
    required this.isAndroidNv21,
  });

  /// Upright frame width matching ML Kit face coordinates.
  int get uprightWidth {
    if (!isAndroidNv21) return width;
    final rot = rotationDegrees % 360;
    return (rot == 90 || rot == 270) ? height : width;
  }

  /// Upright frame height matching ML Kit face coordinates.
  int get uprightHeight {
    if (!isAndroidNv21) return height;
    final rot = rotationDegrees % 360;
    return (rot == 90 || rot == 270) ? width : height;
  }

  /// Returns an independent copy of [bytes] so platform buffers can be recycled.
  LiveFrame copyBytes() => LiveFrame(
        bytes: Uint8List.fromList(bytes),
        width: width,
        height: height,
        bytesPerRow: bytesPerRow,
        rotationDegrees: rotationDegrees,
        isAndroidNv21: isAndroidNv21,
      );
}

/// Square-crop + resize sampling parameters matching FaceNet preprocessing
/// (`max(w, h) * 1.4` around the face box, clamped and center-cropped square).
class FaceCropSampling {
  final int left;
  final int top;
  final int width;
  final int height;
  final int xOffset;
  final int yOffset;
  final double dx;
  final double dy;

  const FaceCropSampling._({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.xOffset,
    required this.yOffset,
    required this.dx,
    required this.dy,
  });

  factory FaceCropSampling.fromBox({
    required double faceLeft,
    required double faceTop,
    required double faceRight,
    required double faceBottom,
    required int frameWidth,
    required int frameHeight,
    required int inputSize,
    double boxScale = 1.4,
  }) {
    final cx = (faceLeft + faceRight) / 2.0;
    final cy = (faceTop + faceBottom) / 2.0;
    final boxSize =
        math.max(faceRight - faceLeft, faceBottom - faceTop) * boxScale;

    int left = (cx - boxSize / 2).round();
    int top = (cy - boxSize / 2).round();
    int width = boxSize.round();
    int height = boxSize.round();

    if (left < 0) left = 0;
    if (top < 0) top = 0;
    if (left + width > frameWidth) width = frameWidth - left;
    if (top + height > frameHeight) height = frameHeight - top;
    if (width <= 0 || height <= 0) {
      left = 0;
      top = 0;
      width = frameWidth;
      height = frameHeight;
    }

    int scaledW = inputSize;
    int scaledH = inputSize;
    if (width < height) {
      scaledH = (inputSize * (height / width)).toInt();
    } else if (width > height) {
      scaledW = (inputSize * (width / height)).toInt();
    }

    final dx = width / scaledW;
    final dy = height / scaledH;
    final xOffset = (scaledW - inputSize) ~/ 2;
    final yOffset = (scaledH - inputSize) ~/ 2;

    return FaceCropSampling._(
      left: left,
      top: top,
      width: width,
      height: height,
      xOffset: xOffset,
      yOffset: yOffset,
      dx: dx,
      dy: dy,
    );
  }

  /// Crop parameters matching Silent-Face-Anti-Spoofing (`CropImage._get_new_box`),
  /// scaling width and height by [boxScale] clamped to frame bounds and
  /// stretching directly to `inputSize x inputSize`.
  factory FaceCropSampling.fromSilentFaceBox({
    required double faceLeft,
    required double faceTop,
    required double faceRight,
    required double faceBottom,
    required int frameWidth,
    required int frameHeight,
    required int inputSize,
    double boxScale = 2.7,
  }) {
    if (frameWidth <= 1 || frameHeight <= 1) {
      return FaceCropSampling._(
        left: 0,
        top: 0,
        width: math.max(1, frameWidth),
        height: math.max(1, frameHeight),
        xOffset: 0,
        yOffset: 0,
        dx: math.max(1, frameWidth) / inputSize,
        dy: math.max(1, frameHeight) / inputSize,
      );
    }

    final bw = math.max(faceRight - faceLeft, 1.0);
    final bh = math.max(faceBottom - faceTop, 1.0);
    final clampedScale = math.min(
      (frameHeight - 1) / bh,
      math.min((frameWidth - 1) / bw, boxScale),
    );
    final nw = bw * clampedScale;
    final nh = bh * clampedScale;
    final cx = faceLeft + bw / 2.0;
    final cy = faceTop + bh / 2.0;

    double x1 = cx - nw / 2.0;
    double y1 = cy - nh / 2.0;
    double x2 = cx + nw / 2.0;
    double y2 = cy + nh / 2.0;

    if (x1 < 0) {
      x2 -= x1;
      x1 = 0;
    }
    if (y1 < 0) {
      y2 -= y1;
      y1 = 0;
    }
    if (x2 > frameWidth - 1) {
      x1 -= x2 - (frameWidth - 1);
      x2 = (frameWidth - 1).toDouble();
    }
    if (y2 > frameHeight - 1) {
      y1 -= y2 - (frameHeight - 1);
      y2 = (frameHeight - 1).toDouble();
    }

    final ix1 = x1.truncate().clamp(0, frameWidth - 1);
    final iy1 = y1.truncate().clamp(0, frameHeight - 1);
    final ix2 = x2.truncate().clamp(ix1, frameWidth - 1);
    final iy2 = y2.truncate().clamp(iy1, frameHeight - 1);

    final cw = math.max(1, ix2 - ix1 + 1);
    final ch = math.max(1, iy2 - iy1 + 1);

    return FaceCropSampling._(
      left: ix1,
      top: iy1,
      width: cw,
      height: ch,
      xOffset: 0,
      yOffset: 0,
      dx: cw / inputSize,
      dy: ch / inputSize,
    );
  }
}

class ImageUtils {
  /// Physically applies any non-1 EXIF orientation to [jpegBytes] and clears
  /// the EXIF orientation tag. Returns original bytes if already upright.
  static Uint8List bakeExifOrientationBytes(Uint8List jpegBytes) {
    final decoded = img.decodeImage(jpegBytes);
    if (decoded == null) {
      throw Exception('Could not decode captured photo.');
    }

    final orientation = decoded.exif.imageIfd.orientation;
    if (!decoded.exif.imageIfd.hasOrientation || orientation == 1) {
      return jpegBytes;
    }

    final baked = img.bakeOrientation(decoded);
    return Uint8List.fromList(img.encodeJpg(baked, quality: 95));
  }

  /// Normalizes a JPEG file on disk in a background isolate so ML Kit and
  /// FaceMatchService agree on upright coordinates.
  static Future<void> bakeExifOrientationFile(String filePath) async {
    await prepareUprightImageFile(filePath);
  }

  /// Ensures [filePath] on disk is upright (baking non-1 EXIF orientation if
  /// needed) and returns its upright bytes and dimensions.
  static Future<({Uint8List bytes, int width, int height})>
      prepareUprightImageFile(String filePath) async {
    return Isolate.run(() {
      final file = File(filePath);
      final rawBytes = file.readAsBytesSync();
      final decoded = img.decodeImage(rawBytes);
      if (decoded == null) {
        throw Exception('Could not decode captured photo.');
      }

      final orientation = decoded.exif.imageIfd.orientation;
      if (!decoded.exif.imageIfd.hasOrientation || orientation == 1) {
        return (
          bytes: rawBytes,
          width: decoded.width,
          height: decoded.height,
        );
      }

      final baked = img.bakeOrientation(decoded);
      final bakedBytes = Uint8List.fromList(img.encodeJpg(baked, quality: 95));
      file.writeAsBytesSync(bakedBytes, flush: true);
      return (
        bytes: bakedBytes,
        width: baked.width,
        height: baked.height,
      );
    });
  }

  /// Converts an Android NV21 frame into an upright JPEG byte array.
  static Uint8List nv21ToUprightJpeg({
    required Uint8List bytes,
    required int width,
    required int height,
    required int rotationDegrees,
  }) {
    final frame = img.Image(width: width, height: height);
    final frameSize = width * height;

    for (int y = 0; y < height; y++) {
      final yRowOffset = y * width;
      final uvRowOffset = frameSize + (y >> 1) * width;
      for (int x = 0; x < width; x++) {
        final yIndex = yRowOffset + x;
        final yVal = yIndex < bytes.length ? bytes[yIndex] : 0;

        final uvOffset = uvRowOffset + (x & ~1);
        final vVal = uvOffset < bytes.length ? bytes[uvOffset] : 128;
        final uVal = (uvOffset + 1) < bytes.length ? bytes[uvOffset + 1] : 128;

        final r = (yVal + 1.402 * (vVal - 128)).round().clamp(0, 255);
        final g = (yVal - 0.344136 * (uVal - 128) - 0.714136 * (vVal - 128))
            .round()
            .clamp(0, 255);
        final b = (yVal + 1.772 * (uVal - 128)).round().clamp(0, 255);

        frame.setPixelRgb(x, y, r, g, b);
      }
    }

    final upright = (rotationDegrees % 360 != 0)
        ? img.copyRotate(frame, angle: rotationDegrees % 360)
        : frame;

    return Uint8List.fromList(img.encodeJpg(upright, quality: 92));
  }

  /// Converts an iOS BGRA8888 frame into a JPEG byte array.
  static Uint8List bgra8888ToUprightJpeg({
    required Uint8List bytes,
    required int width,
    required int height,
    required int bytesPerRow,
  }) {
    final frame = img.Image(width: width, height: height);

    for (int y = 0; y < height; y++) {
      final rowOffset = y * bytesPerRow;
      for (int x = 0; x < width; x++) {
        final px = rowOffset + x * 4;
        if (px + 2 >= bytes.length) break;
        final b = bytes[px];
        final g = bytes[px + 1];
        final r = bytes[px + 2];
        frame.setPixelRgb(x, y, r, g, b);
      }
    }

    return Uint8List.fromList(img.encodeJpg(frame, quality: 92));
  }

  /// Encodes a captured [LiveFrame] as an upright JPEG file at [outputPath].
  static Future<String> writeLiveFrameToJpeg(
    LiveFrame frame,
    String outputPath,
  ) async {
    await Isolate.run(() {
      final jpegBytes = frame.isAndroidNv21
          ? nv21ToUprightJpeg(
              bytes: frame.bytes,
              width: frame.width,
              height: frame.height,
              rotationDegrees: frame.rotationDegrees,
            )
          : bgra8888ToUprightJpeg(
              bytes: frame.bytes,
              width: frame.width,
              height: frame.height,
              bytesPerRow: frame.bytesPerRow,
            );
      File(outputPath).writeAsBytesSync(jpegBytes, flush: true);
    });
    return outputPath;
  }

  /// Extracts a normalized FaceNet input tensor directly from a [LiveFrame]
  /// around [faceLeft, faceTop, faceRight, faceBottom] (in upright frame
  /// coordinates) without converting or encoding the full frame.
  static Float32List extractFaceFloat32FromLiveFrame({
    required LiveFrame frame,
    required double faceLeft,
    required double faceTop,
    required double faceRight,
    required double faceBottom,
    required int inputSize,
    double boxScale = 1.4,
    double mean = 127.5,
    double std = 128.0,
    bool isNchw = false,
    bool isBgr = false,
    bool stretchResize = false,
    Float32List? targetBuffer,
  }) {
    final uprightW = frame.uprightWidth;
    final uprightH = frame.uprightHeight;
    final sampling = stretchResize
        ? FaceCropSampling.fromSilentFaceBox(
            faceLeft: faceLeft,
            faceTop: faceTop,
            faceRight: faceRight,
            faceBottom: faceBottom,
            frameWidth: uprightW,
            frameHeight: uprightH,
            inputSize: inputSize,
            boxScale: boxScale,
          )
        : FaceCropSampling.fromBox(
            faceLeft: faceLeft,
            faceTop: faceTop,
            faceRight: faceRight,
            faceBottom: faceBottom,
            frameWidth: uprightW,
            frameHeight: uprightH,
            inputSize: inputSize,
            boxScale: boxScale,
          );

    final out = targetBuffer ?? Float32List(inputSize * inputSize * 3);
    final bytes = frame.bytes;
    final maxUx = (uprightW - 1).toDouble();
    final maxUy = (uprightH - 1).toDouble();
    final sensorW = frame.width;
    final sensorH = frame.height;
    final rot = frame.isAndroidNv21 ? (frame.rotationDegrees % 360) : 0;

    final int nv21Stride = frame.isAndroidNv21
        ? ((frame.bytesPerRow > sensorW &&
                bytes.length >=
                    frame.bytesPerRow * sensorH +
                        frame.bytesPerRow * (sensorH ~/ 2))
            ? frame.bytesPerRow
            : sensorW)
        : 0;
    final int nv21FrameSize = nv21Stride * sensorH;
    final int planeSize = inputSize * inputSize;

    int idx = 0;
    for (int oy = 0; oy < inputSize; oy++) {
      final uyRaw = sampling.top + (oy + sampling.yOffset) * sampling.dy;
      final uy = uyRaw < 0.0 ? 0.0 : (uyRaw > maxUy ? maxUy : uyRaw);

      for (int ox = 0; ox < inputSize; ox++) {
        final uxRaw = sampling.left + (ox + sampling.xOffset) * sampling.dx;
        final ux = uxRaw < 0.0 ? 0.0 : (uxRaw > maxUx ? maxUx : uxRaw);

        final double fsx;
        final double fsy;
        switch (rot) {
          case 90:
            fsx = uy;
            fsy = (sensorH - 1) - ux;
          case 180:
            fsx = (sensorW - 1) - ux;
            fsy = (sensorH - 1) - uy;
          case 270:
            fsx = (sensorW - 1) - uy;
            fsy = ux;
          default:
            fsx = ux;
            fsy = uy;
        }

        final sx0 = fsx.floor().clamp(0, sensorW - 1);
        final sy0 = fsy.floor().clamp(0, sensorH - 1);
        final sx1 = sx0 + 1 < sensorW ? sx0 + 1 : sx0;
        final sy1 = sy0 + 1 < sensorH ? sy0 + 1 : sy0;
        final fx = fsx - sx0;
        final fy = fsy - sy0;
        final invFx = 1.0 - fx;
        final invFy = 1.0 - fy;
        final w00 = invFx * invFy;
        final w10 = fx * invFy;
        final w01 = invFx * fy;
        final w11 = fx * fy;

        final double r;
        final double g;
        final double b;

        if (frame.isAndroidNv21) {
          final row0 = sy0 * nv21Stride;
          final row1 = sy1 * nv21Stride;
          final i00 = row0 + sx0;
          final i10 = row0 + sx1;
          final i01 = row1 + sx0;
          final i11 = row1 + sx1;

          final y00 = i00 < bytes.length ? bytes[i00] : 0;
          final y10 = i10 < bytes.length ? bytes[i10] : 0;
          final y01 = i01 < bytes.length ? bytes[i01] : 0;
          final y11 = i11 < bytes.length ? bytes[i11] : 0;
          final yVal = w00 * y00 + w10 * y10 + w01 * y01 + w11 * y11;

          final cx = fsx.round().clamp(0, sensorW - 1);
          final cy = fsy.round().clamp(0, sensorH - 1);
          final uvOffset = nv21FrameSize + (cy >> 1) * nv21Stride + (cx & ~1);
          final vDelta = (uvOffset < bytes.length ? bytes[uvOffset] : 128) - 128;
          final uDelta =
              ((uvOffset + 1) < bytes.length ? bytes[uvOffset + 1] : 128) - 128;

          r = (yVal + 1.402 * vDelta).clamp(0.0, 255.0);
          g = (yVal - 0.344136 * uDelta - 0.714136 * vDelta).clamp(0.0, 255.0);
          b = (yVal + 1.772 * uDelta).clamp(0.0, 255.0);
        } else {
          final stride = frame.bytesPerRow;
          final p00 = sy0 * stride + sx0 * 4;
          final p10 = sy0 * stride + sx1 * 4;
          final p01 = sy1 * stride + sx0 * 4;
          final p11 = sy1 * stride + sx1 * 4;

          final b00 = (p00 < bytes.length) ? bytes[p00] : 0;
          final g00 = (p00 + 1 < bytes.length) ? bytes[p00 + 1] : 0;
          final r00 = (p00 + 2 < bytes.length) ? bytes[p00 + 2] : 0;

          final b10 = (p10 < bytes.length) ? bytes[p10] : b00;
          final g10 = (p10 + 1 < bytes.length) ? bytes[p10 + 1] : g00;
          final r10 = (p10 + 2 < bytes.length) ? bytes[p10 + 2] : r00;

          final b01 = (p01 < bytes.length) ? bytes[p01] : b00;
          final g01 = (p01 + 1 < bytes.length) ? bytes[p01 + 1] : g00;
          final r01 = (p01 + 2 < bytes.length) ? bytes[p01 + 2] : r00;

          final b11 = (p11 < bytes.length) ? bytes[p11] : b00;
          final g11 = (p11 + 1 < bytes.length) ? bytes[p11 + 1] : g00;
          final r11 = (p11 + 2 < bytes.length) ? bytes[p11 + 2] : r00;

          r = w00 * r00 + w10 * r10 + w01 * r01 + w11 * r11;
          g = w00 * g00 + w10 * g10 + w01 * g01 + w11 * g11;
          b = w00 * b00 + w10 * b10 + w01 * b01 + w11 * b11;
        }

        final nr = (r - mean) / std;
        final ng = (g - mean) / std;
        final nb = (b - mean) / std;
        final c0 = isBgr ? nb : nr;
        final c1 = ng;
        final c2 = isBgr ? nr : nb;

        if (isNchw) {
          final pxIndex = oy * inputSize + ox;
          out[pxIndex] = c0;
          out[planeSize + pxIndex] = c1;
          out[2 * planeSize + pxIndex] = c2;
        } else {
          out[idx++] = c0;
          out[idx++] = c1;
          out[idx++] = c2;
        }
      }
    }

    return out;
  }

  /// Extracts a normalized FaceNet / anti-spoof input tensor from upright
  /// encoded image bytes using bilinear interpolation.
  static Float32List extractFaceFloat32FromImageBytes({
    required Uint8List rawImageBytes,
    required double faceLeft,
    required double faceTop,
    required double faceRight,
    required double faceBottom,
    required int inputSize,
    double boxScale = 1.4,
    double mean = 127.5,
    double std = 128.0,
    bool isNchw = false,
    bool isBgr = false,
    bool stretchResize = false,
    Float32List? targetBuffer,
  }) {
    final decoded = img.decodeImage(rawImageBytes);
    if (decoded == null) {
      throw Exception('Could not decode image bytes.');
    }

    final sampling = stretchResize
        ? FaceCropSampling.fromSilentFaceBox(
            faceLeft: faceLeft,
            faceTop: faceTop,
            faceRight: faceRight,
            faceBottom: faceBottom,
            frameWidth: decoded.width,
            frameHeight: decoded.height,
            inputSize: inputSize,
            boxScale: boxScale,
          )
        : FaceCropSampling.fromBox(
            faceLeft: faceLeft,
            faceTop: faceTop,
            faceRight: faceRight,
            faceBottom: faceBottom,
            frameWidth: decoded.width,
            frameHeight: decoded.height,
            inputSize: inputSize,
            boxScale: boxScale,
          );

    final cropped = img.copyCrop(
      decoded,
      x: sampling.left,
      y: sampling.top,
      width: sampling.width,
      height: sampling.height,
    );
    final resized = stretchResize
        ? img.copyResize(
            cropped,
            width: inputSize,
            height: inputSize,
            interpolation: img.Interpolation.linear,
          )
        : img.copyResizeCropSquare(
            cropped,
            size: inputSize,
            interpolation: img.Interpolation.linear,
          );

    final out = targetBuffer ?? Float32List(inputSize * inputSize * 3);
    final planeSize = inputSize * inputSize;
    int idx = 0;
    for (int y = 0; y < inputSize; y++) {
      for (int x = 0; x < inputSize; x++) {
        final pixel = resized.getPixel(x, y);
        final nr = (pixel.r - mean) / std;
        final ng = (pixel.g - mean) / std;
        final nb = (pixel.b - mean) / std;
        final c0 = isBgr ? nb : nr;
        final c1 = ng;
        final c2 = isBgr ? nr : nb;
        if (isNchw) {
          final pxIndex = y * inputSize + x;
          out[pxIndex] = c0;
          out[planeSize + pxIndex] = c1;
          out[2 * planeSize + pxIndex] = c2;
        } else {
          out[idx++] = c0;
          out[idx++] = c1;
          out[idx++] = c2;
        }
      }
    }
    return out;
  }
}
