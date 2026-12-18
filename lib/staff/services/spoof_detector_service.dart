// lib/services/spoof_detector_service.dart
//
// Background-isolate TFLite anti-spoofing service (MiniFASNet / Silent-Face).
// Loads a TFLite anti-spoof model from assets/models/ (configurable via
// LivenessConfig.spoofModelAsset), crops around the ML Kit bounding box with
// margin, runs inference off the UI thread, and returns a "real" probability
// score in [0.0, 1.0].

import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import 'image_utils.dart';
import 'liveness_config.dart';

/// Thrown when the configured anti-spoof TFLite asset is missing from assets/models/.
class SpoofModelMissingException implements Exception {
  final String modelAsset;
  final String message;

  SpoofModelMissingException(this.modelAsset)
      : message =
            'Anti-spoof model not found at "$modelAsset". '
            'Follow assets/models/README.md to add minifasnet.tflite.';

  @override
  String toString() => message;
}

/// Abstract interface for passive anti-spoofing detectors so tests and
/// alternative models can swap implementations cleanly.
abstract class SpoofDetector {
  bool get isInitialized;
  bool get isModelAvailable;
  String? get initError;
  String get modelAssetPath;

  Future<void> init({String? modelAsset, int numThreads = 2});

  /// Returns a "real face" probability in `[0.0, 1.0]` for a live NV21/BGRA frame.
  Future<double> scoreLiveFrame({
    required LiveFrame frame,
    required Rect faceBox,
  });

  /// Returns a "real face" probability in `[0.0, 1.0]` for upright encoded image bytes.
  Future<double> scoreImageBytes({
    required Uint8List imageBytes,
    required Rect faceBox,
  });

  Future<void> dispose();
}

class SpoofDetectorService implements SpoofDetector {
  static final SpoofDetectorService instance = SpoofDetectorService._internal();

  factory SpoofDetectorService({LivenessConfig? config}) {
    if (config == null) return instance;
    return SpoofDetectorService._internal(config);
  }

  SpoofDetectorService._internal([this._config = LivenessConfig.defaults]);

  final LivenessConfig _config;
  _SpoofWorker? _worker;
  Future<void>? _initializing;
  bool _initialized = false;
  bool _modelAvailable = false;
  String? _initError;
  late String _activeModelAsset = _config.spoofModelAsset;

  @override
  bool get isInitialized => _initialized;

  @override
  bool get isModelAvailable => _modelAvailable;

  @override
  String? get initError => _initError;

  @override
  String get modelAssetPath => _activeModelAsset;

  /// Loads the TFLite anti-spoof model into a persistent background isolate.
  /// If the model asset has not yet been placed in `assets/models/`, records
  /// [initError] cleanly without crashing app startup so the UI can surface
  /// setup instructions.
  @override
  Future<void> init({
    String? modelAsset,
    int numThreads = 2,
  }) async {
    final targetAsset = modelAsset ?? _config.spoofModelAsset;
    if (_initialized &&
        _modelAvailable &&
        _worker != null &&
        _activeModelAsset == targetAsset) {
      return;
    }
    if (_initializing != null) {
      return _initializing!;
    }

    _initializing = _doInit(modelAsset: targetAsset, numThreads: numThreads);
    try {
      await _initializing!;
    } finally {
      _initializing = null;
    }
  }

  Future<void> _doInit({
    required String modelAsset,
    required int numThreads,
  }) async {
    _activeModelAsset = modelAsset;
    _initError = null;
    _modelAvailable = false;

    final ByteData assetData;
    try {
      assetData = await rootBundle.load(modelAsset);
    } catch (_) {
      _initError = SpoofModelMissingException(modelAsset).message;
      _initialized = true;
      _modelAvailable = false;
      return;
    }

    final modelFile = await _ensureModelFile(
      modelAsset,
      assetData,
      forceOverwrite: false,
    );

    try {
      await _worker?.close();
      _worker = await _SpoofWorker.spawn(
        modelFile.path,
        config: _config,
        numThreads: numThreads,
      );
    } catch (_) {
      final freshFile = await _ensureModelFile(
        modelAsset,
        assetData,
        forceOverwrite: true,
      );
      _worker = await _SpoofWorker.spawn(
        freshFile.path,
        config: _config,
        numThreads: numThreads,
      );
    }

    _modelAvailable = true;
    _initialized = true;
  }

  Future<File> _ensureModelFile(
    String modelAsset,
    ByteData data, {
    required bool forceOverwrite,
  }) async {
    final supportDir = await getApplicationSupportDirectory();
    final modelsDir = Directory(p.join(supportDir.path, 'models'));
    if (!await modelsDir.exists()) {
      await modelsDir.create(recursive: true);
    }

    final fileName = p.basename(modelAsset);
    final modelFile = File(p.join(modelsDir.path, fileName));
    final stampFile = File(p.join(modelsDir.path, '$fileName.stamp'));

    if (!forceOverwrite &&
        await modelFile.exists() &&
        await modelFile.length() > 1024 &&
        await stampFile.exists() &&
        (await stampFile.readAsString()).trim() == modelAsset) {
      return modelFile;
    }

    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );

    final tmpFile = File('${modelFile.path}.tmp');
    await tmpFile.writeAsBytes(bytes, flush: true);
    if (await modelFile.exists()) {
      await modelFile.delete();
    }
    await tmpFile.rename(modelFile.path);
    await stampFile.writeAsString(modelAsset, flush: true);
    return modelFile;
  }

  void _ensureReady() {
    if (!_initialized) {
      throw StateError(
        'SpoofDetectorService not initialized. Call init() first.',
      );
    }
    if (!_modelAvailable || _worker == null) {
      throw SpoofModelMissingException(_activeModelAsset);
    }
  }

  @override
  Future<double> scoreLiveFrame({
    required LiveFrame frame,
    required Rect faceBox,
  }) async {
    _ensureReady();
    return _worker!.scoreLiveFrame(frame: frame, faceBox: faceBox);
  }

  @override
  Future<double> scoreImageBytes({
    required Uint8List imageBytes,
    required Rect faceBox,
  }) async {
    _ensureReady();
    return _worker!.scoreImageBytes(imageBytes: imageBytes, faceBox: faceBox);
  }

  @override
  Future<void> dispose() async {
    await _worker?.close();
    _worker = null;
    _initialized = false;
    _modelAvailable = false;
  }

  /// Converts raw model output logits or softmax probabilities into a
  /// calibrated "real" probability in `[0.0, 1.0]`.
  static double logitsToRealProbability(
    List<double> logits, {
    int realClassIndex = 1,
    bool isSoftmax = false,
  }) {
    if (logits.isEmpty) return 0.0;
    if (logits.length == 1) {
      final v = logits.first;
      if (v >= 0.0 && v <= 1.0) return v;
      return 1.0 / (1.0 + math.exp(-v));
    }

    final idx = realClassIndex.clamp(0, logits.length - 1);
    if (isSoftmax) {
      return logits[idx].clamp(0.0, 1.0);
    }
    // Auto-detect pre-normalized softmax outputs if values are in [0, 1] and sum to ~1.
    final sum = logits.fold<double>(0.0, (a, b) => a + b);
    if (logits.every((v) => v >= 0.0 && v <= 1.0) && (sum - 1.0).abs() < 1e-3) {
      return logits[idx].clamp(0.0, 1.0);
    }

    double maxLogit = logits[0];
    for (int i = 1; i < logits.length; i++) {
      if (logits[i] > maxLogit) maxLogit = logits[i];
    }

    double sumExp = 0.0;
    double targetExp = 0.0;
    for (int i = 0; i < logits.length; i++) {
      final e = math.exp(logits[i] - maxLogit);
      sumExp += e;
      if (i == idx) targetExp = e;
    }
    if (sumExp <= 0.0) return 0.0;
    return (targetExp / sumExp).clamp(0.0, 1.0);
  }
}

// ─── Persistent background isolate worker ────────────────────────────────────

class _SpoofWorker {
  final Isolate _isolate;
  final SendPort _commandPort;
  final ReceivePort _responsePort;
  final Map<int, Completer<double>> _pending = {};
  Future<void> _queueTail = Future.value();
  int _nextJobId = 1;
  bool _closed = false;

  _SpoofWorker._(
    this._isolate,
    this._commandPort,
    this._responsePort,
  ) {
    _responsePort.listen(_onResponse);
  }

  static Future<_SpoofWorker> spawn(
    String modelPath, {
    required LivenessConfig config,
    int numThreads = 2,
  }) async {
    final initPort = ReceivePort();
    final responsePort = ReceivePort();
    final isolate = await Isolate.spawn(
      _spoofWorkerEntry,
      {
        'initPort': initPort.sendPort,
        'responsePort': responsePort.sendPort,
        'modelPath': modelPath,
        'numThreads': numThreads,
        'cropScale': config.spoofCropScale,
        'realClassIndex': config.spoofRealClassIndex,
        'isBgr': config.spoofInputIsBgr,
        'mean': config.spoofInputMean,
        'std': config.spoofInputStd,
        'outputIsSoftmax': config.spoofOutputIsSoftmax,
      },
      debugName: 'SpoofDetectorWorker',
    );

    final initResult = await initPort.first as Map<String, Object?>;
    initPort.close();

    if (initResult['ok'] != true) {
      responsePort.close();
      isolate.kill(priority: Isolate.immediate);
      throw Exception(
        initResult['error'] ?? 'Failed to initialize anti-spoof TFLite worker',
      );
    }

    return _SpoofWorker._(
      isolate,
      initResult['commandPort']! as SendPort,
      responsePort,
    );
  }

  Future<double> scoreLiveFrame({
    required LiveFrame frame,
    required Rect faceBox,
  }) {
    return _enqueue({
      'type': 'live',
      'bytes': TransferableTypedData.fromList([frame.bytes]),
      'width': frame.width,
      'height': frame.height,
      'bytesPerRow': frame.bytesPerRow,
      'rotationDegrees': frame.rotationDegrees,
      'isAndroidNv21': frame.isAndroidNv21,
      'left': faceBox.left,
      'top': faceBox.top,
      'right': faceBox.right,
      'bottom': faceBox.bottom,
    });
  }

  Future<double> scoreImageBytes({
    required Uint8List imageBytes,
    required Rect faceBox,
  }) {
    return _enqueue({
      'type': 'jpeg',
      'bytes': TransferableTypedData.fromList([imageBytes]),
      'left': faceBox.left,
      'top': faceBox.top,
      'right': faceBox.right,
      'bottom': faceBox.bottom,
    });
  }

  Future<double> _enqueue(Map<String, Object?> payload) {
    if (_closed) {
      return Future.error(StateError('Spoof worker is closed.'));
    }
    final completer = Completer<double>();
    _queueTail = _queueTail.then((_) async {
      if (_closed) {
        completer.completeError(StateError('Spoof worker is closed.'));
        return;
      }
      final jobId = _nextJobId++;
      _pending[jobId] = completer;
      payload['jobId'] = jobId;
      _commandPort.send(payload);
      try {
        await completer.future;
      } catch (_) {}
    });
    return completer.future;
  }

  void _onResponse(dynamic message) {
    if (message is! Map) return;
    final jobId = message['jobId'] as int?;
    if (jobId == null) return;
    final completer = _pending.remove(jobId);
    if (completer == null || completer.isCompleted) return;

    if (message['ok'] == true) {
      completer.complete((message['score'] as num).toDouble());
    } else {
      completer.completeError(
        Exception(message['error'] ?? 'Spoof worker failed'),
      );
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('Spoof worker closed.'));
      }
    }
    _pending.clear();
    _commandPort.send({'type': 'close'});
    _responsePort.close();
    _isolate.kill(priority: Isolate.immediate);
  }
}

void _spoofWorkerEntry(Map<String, Object?> args) {
  final initPort = args['initPort']! as SendPort;
  final responsePort = args['responsePort']! as SendPort;
  final modelPath = args['modelPath']! as String;
  final numThreads = args['numThreads']! as int;
  final cropScale = args['cropScale']! as double;
  final realClassIndex = args['realClassIndex']! as int;
  final isBgr = args['isBgr']! as bool;
  final mean = args['mean']! as double;
  final std = args['std']! as double;
  final outputIsSoftmax = args['outputIsSoftmax']! as bool;

  late final Interpreter interpreter;
  try {
    final options = InterpreterOptions()..threads = numThreads;
    interpreter = Interpreter.fromFile(File(modelPath), options: options);
  } catch (e) {
    initPort.send({'ok': false, 'error': e.toString()});
    return;
  }

  final inputTensor = interpreter.getInputTensor(0);
  final outputTensor = interpreter.getOutputTensor(0);
  final inputShape = inputTensor.shape;
  final outputShape = outputTensor.shape;
  final inputType = inputTensor.type;
  final outputType = outputTensor.type;

  final bool isNchw = inputShape.length == 4 && inputShape[1] == 3;
  final int inputSize = inputShape.length == 4
      ? (isNchw ? inputShape[2] : inputShape[1])
      : (inputShape.length == 3 ? inputShape[0] : 80);

  final int numClasses;
  if (outputShape.length == 2 && outputShape[0] == 1) {
    numClasses = outputShape[1];
  } else if (outputShape.length == 2 && outputShape[1] == 1) {
    numClasses = outputShape[0];
  } else if (outputShape.length == 1) {
    numClasses = outputShape[0];
  } else {
    interpreter.close();
    initPort.send({
      'ok': false,
      'error': 'Unsupported anti-spoof output shape: $outputShape',
    });
    return;
  }

  final floatInputBuffer = Float32List(inputSize * inputSize * 3);
  final uint8InputBuffer = inputType == TensorType.uint8
      ? Uint8List(inputSize * inputSize * 3)
      : null;
  final floatOutputBuffer =
      outputType == TensorType.float32 ? Float32List(numClasses) : null;

  final commandPort = ReceivePort();
  initPort.send({'ok': true, 'commandPort': commandPort.sendPort});

  commandPort.listen((dynamic message) {
    if (message is! Map) return;
    final type = message['type'] as String?;
    if (type == 'close') {
      commandPort.close();
      interpreter.close();
      return;
    }

    final jobId = message['jobId'] as int;
    try {
      final transferable = message['bytes']! as TransferableTypedData;
      final bytes = transferable.materialize().asUint8List();
      final left = (message['left']! as num).toDouble();
      final top = (message['top']! as num).toDouble();
      final right = (message['right']! as num).toDouble();
      final bottom = (message['bottom']! as num).toDouble();

      if (type == 'live') {
        final frame = LiveFrame(
          bytes: bytes,
          width: message['width']! as int,
          height: message['height']! as int,
          bytesPerRow: message['bytesPerRow']! as int,
          rotationDegrees: message['rotationDegrees']! as int,
          isAndroidNv21: message['isAndroidNv21']! as bool,
        );
        ImageUtils.extractFaceFloat32FromLiveFrame(
          frame: frame,
          faceLeft: left,
          faceTop: top,
          faceRight: right,
          faceBottom: bottom,
          inputSize: inputSize,
          boxScale: cropScale,
          mean: mean,
          std: std,
          isNchw: isNchw,
          isBgr: isBgr,
          stretchResize: true,
          targetBuffer: floatInputBuffer,
        );
      } else {
        ImageUtils.extractFaceFloat32FromImageBytes(
          rawImageBytes: bytes,
          faceLeft: left,
          faceTop: top,
          faceRight: right,
          faceBottom: bottom,
          inputSize: inputSize,
          boxScale: cropScale,
          mean: mean,
          std: std,
          isNchw: isNchw,
          isBgr: isBgr,
          stretchResize: true,
          targetBuffer: floatInputBuffer,
        );
      }

      if (inputType == TensorType.uint8 && uint8InputBuffer != null) {
        for (int i = 0; i < floatInputBuffer.length; i++) {
          uint8InputBuffer[i] = floatInputBuffer[i].round().clamp(0, 255);
        }
        inputTensor.setTo(uint8InputBuffer.buffer);
      } else {
        inputTensor.setTo(floatInputBuffer.buffer);
      }

      interpreter.invoke();

      final List<double> logits;
      if (floatOutputBuffer != null) {
        outputTensor.copyTo(floatOutputBuffer.buffer);
        logits = floatOutputBuffer;
      } else {
        final fallbackBuf = outputShape.length == 2
            ? List.generate(outputShape[0], (_) => List.filled(outputShape[1], 0.0))
            : List.filled(outputShape[0], 0.0);
        outputTensor.copyTo(fallbackBuf);
        logits = outputShape.length == 2
            ? (fallbackBuf[0] as List)
                .map((e) => (e as num).toDouble())
                .toList()
            : (fallbackBuf as List)
                .map((e) => (e as num).toDouble())
                .toList();
      }

      final score = SpoofDetectorService.logitsToRealProbability(
        logits,
        realClassIndex: realClassIndex,
        isSoftmax: outputIsSoftmax,
      );
      responsePort.send({'jobId': jobId, 'ok': true, 'score': score});
    } catch (e) {
      responsePort.send({'jobId': jobId, 'ok': false, 'error': e.toString()});
    }
  });
}
