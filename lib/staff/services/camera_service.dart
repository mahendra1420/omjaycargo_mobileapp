// lib/services/camera_service.dart
//
// Wraps CameraController lifecycle, permission/error mapping, and InputImage
// construction (NV21 on Android, BGRA8888 on iOS) for ML Kit processing.

import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'image_utils.dart';

/// Thrown when OS camera access is denied or restricted.
class CameraPermissionException implements Exception {
  final String message;
  final bool isPermanent;

  const CameraPermissionException(this.message, {this.isPermanent = false});

  @override
  String toString() => message;
}

/// Thrown when no front-facing camera exists on the device.
class NoFrontCameraException implements Exception {
  final String message;

  const NoFrontCameraException([
    this.message = 'No front camera found on this device.',
  ]);

  @override
  String toString() => message;
}

class CameraService {
  static const Map<DeviceOrientation, int> _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  CameraController? _controller;
  bool _isStreaming = false;

  CameraController? get controller => _controller;
  bool get isInitialized => _controller?.value.isInitialized ?? false;

  /// Initialize the front camera with [enableAudio] disabled.
  /// Throws [NoFrontCameraException], [CameraPermissionException], or [CameraException].
  Future<void> initFrontCamera({
    ResolutionPreset preset = ResolutionPreset.high,
  }) async {
    final List<CameraDescription> cameras;
    try {
      cameras = await availableCameras();
    } on CameraException catch (e) {
      throw _mapCameraException(e);
    }

    CameraDescription? front;
    for (final cam in cameras) {
      if (cam.lensDirection == CameraLensDirection.front) {
        front = cam;
        break;
      }
    }
    if (front == null) {
      throw const NoFrontCameraException();
    }

    await dispose();

    final controller = CameraController(
      front,
      preset,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );

    try {
      await controller.initialize();
      _controller = controller;
    } on CameraException catch (e) {
      await controller.dispose();
      throw _mapCameraException(e);
    } catch (e) {
      await controller.dispose();
      rethrow;
    }
  }

  /// Start streaming camera frames converted into ML Kit [InputImage]s + [LiveFrame]s.
  Future<void> startImageStream(
    void Function(InputImage inputImage, LiveFrame liveFrame) onFrame,
  ) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (_isStreaming) return;
    _isStreaming = true;

    try {
      await ctrl.startImageStream((CameraImage img) {
        final pair = _buildInputImage(img, ctrl);
        if (pair != null) onFrame(pair.$1, pair.$2);
      });
    } catch (e) {
      _isStreaming = false;
      rethrow;
    }
  }

  /// Stop the live camera image stream if currently active.
  Future<void> stopImageStream() async {
    if (!_isStreaming && !(_controller?.value.isStreamingImages ?? false)) {
      return;
    }
    _isStreaming = false;
    try {
      if (_controller?.value.isStreamingImages ?? false) {
        await _controller?.stopImageStream();
      }
    } catch (_) {}
  }

  /// Capture a still photo and return the resulting [XFile].
  Future<XFile> takePicture() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) {
      throw Exception('Camera not initialized.');
    }
    return ctrl.takePicture();
  }

  /// Dispose the active [CameraController] (safe to call repeatedly).
  Future<void> dispose() async {
    await stopImageStream();
    final ctrl = _controller;
    _controller = null;
    await ctrl?.dispose();
  }

  Exception _mapCameraException(CameraException e) {
    switch (e.code) {
      case 'CameraAccessDenied':
        return const CameraPermissionException(
          'Camera permission was denied. Please grant camera access and try again.',
        );
      case 'CameraAccessDeniedWithoutPrompt':
        return const CameraPermissionException(
          'Camera permission was previously denied. Please enable it in device Settings.',
          isPermanent: true,
        );
      case 'CameraAccessRestricted':
        return const CameraPermissionException(
          'Camera access is restricted on this device.',
          isPermanent: true,
        );
      default:
        return Exception(e.description ?? e.code);
    }
  }

  // ─── InputImage construction ───────────────────────────────────────────────

  (InputImage, LiveFrame)? _buildInputImage(
    CameraImage image,
    CameraController controller,
  ) {
    final camera = controller.description;
    final sensorOrientation = camera.sensorOrientation;

    InputImageRotation? rotation;
    int rotationDegrees = 0;

    if (Platform.isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
      rotationDegrees = 0; // AVFoundation already outputs upright BGRA buffers.
    } else if (Platform.isAndroid) {
      var rotationCompensation =
          _orientations[controller.value.deviceOrientation];
      if (rotationCompensation == null) return null;

      if (camera.lensDirection == CameraLensDirection.front) {
        rotationCompensation = (sensorOrientation + rotationCompensation) % 360;
      } else {
        rotationCompensation =
            (sensorOrientation - rotationCompensation + 360) % 360;
      }
      rotationDegrees = rotationCompensation;
      rotation = InputImageRotationValue.fromRawValue(rotationCompensation);
    }
    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null ||
        (Platform.isAndroid && format != InputImageFormat.nv21) ||
        (Platform.isIOS && format != InputImageFormat.bgra8888)) {
      return null;
    }

    if (image.planes.isEmpty) return null;

    final Uint8List bytes;
    final int bytesPerRow;

    if (image.planes.length == 1) {
      final plane = image.planes.first;
      bytes = plane.bytes;
      bytesPerRow = plane.bytesPerRow;
    } else if (Platform.isAndroid) {
      final allBytes = WriteBuffer();
      for (final plane in image.planes) {
        allBytes.putUint8List(plane.bytes);
      }
      bytes = allBytes.done().buffer.asUint8List();
      bytesPerRow = image.planes.first.bytesPerRow;
    } else {
      return null;
    }

    final inputImage = InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: bytesPerRow,
      ),
    );

    final liveFrame = LiveFrame(
      bytes: bytes,
      width: image.width,
      height: image.height,
      bytesPerRow: bytesPerRow,
      rotationDegrees: rotationDegrees,
      isAndroidNv21: Platform.isAndroid,
    );

    return (inputImage, liveFrame);
  }
}
