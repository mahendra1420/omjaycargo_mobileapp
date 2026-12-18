// lib/services/face_match_service.dart
//
// Fast, persistent-isolate FaceNet embedding & 1:1 / 1:N verification service.
// Shares the exact same `face_verification.db` SQLite schema so existing
// registered employee face embeddings remain 100% compatible.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import 'image_utils.dart';

/// Similarity threshold for face verification (cosine similarity 0.0–1.0).
const double kVerifyThreshold = 0.70;

/// Similarity threshold for pre-blink / live-frame anti-swap consistency.
const double kLiveBlinkVerifyThreshold = 0.60;

/// Default FaceNet TFLite asset bundled by the face_verification package.
const String kDefaultFaceModelAsset =
    'packages/face_verification/assets/models/facenet.tflite';

class FaceMatchService {
  static final FaceMatchService instance = FaceMatchService._internal();

  factory FaceMatchService() => instance;

  FaceMatchService._internal();

  Database? _db;
  _EmbedderWorker? _worker;
  Future<void>? _initializing;
  bool _initialized = false;

  bool get isInitialized => _initialized;

  /// Initialize SQLite face store and load the FaceNet model once inside a
  /// persistent background worker isolate (memory-mapped via file path).
  Future<void> init({
    String modelAsset = kDefaultFaceModelAsset,
    int numThreads = 4,
  }) async {
    if (_initialized && _worker != null && _db != null && _db!.isOpen) {
      return;
    }
    if (_initializing != null) {
      return _initializing!;
    }

    _initializing = _doInit(modelAsset: modelAsset, numThreads: numThreads);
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
    await _ensureDbOpen();

    final modelFile = await _ensureModelFile(modelAsset, forceOverwrite: false);
    try {
      _worker = await _EmbedderWorker.spawn(
        modelFile.path,
        numThreads: numThreads,
      );
    } catch (_) {
      // If cached model file was corrupted or incomplete, re-extract once.
      final freshFile = await _ensureModelFile(modelAsset, forceOverwrite: true);
      _worker = await _EmbedderWorker.spawn(
        freshFile.path,
        numThreads: numThreads,
      );
    }

    _initialized = true;
  }

  Future<Database> _ensureDbOpen() async {
    if (_db != null && _db!.isOpen) {
      return _db!;
    }
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(dir.path, 'face_verification.db');
    _db = await openDatabase(
      dbPath,
      version: 4,
      onCreate: (db, v) async {
        await db.execute('''
          CREATE TABLE faces (
            id TEXT NOT NULL,
            image_id TEXT NOT NULL,
            name TEXT,
            embedding TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            PRIMARY KEY (id, image_id)
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 3) {
          await db.execute('DROP TABLE IF EXISTS faces');
          await db.execute('''
            CREATE TABLE faces (
              id TEXT NOT NULL,
              image_id TEXT NOT NULL,
              name TEXT,
              embedding TEXT NOT NULL,
              created_at INTEGER NOT NULL,
              PRIMARY KEY (id, image_id)
            )
          ''');
        }
        if (oldVersion < 4) {
          final columns = await db.rawQuery('PRAGMA table_info(faces)');
          final hasName = columns.any((row) => row['name'] == 'name');
          if (!hasName) {
            await db.execute('ALTER TABLE faces ADD COLUMN name TEXT');
          }
        }
      },
    );
    return _db!;
  }

  Future<File> _ensureModelFile(
    String modelAsset, {
    required bool forceOverwrite,
  }) async {
    final supportDir = await getApplicationSupportDirectory();
    final modelsDir = Directory(p.join(supportDir.path, 'models'));
    if (!await modelsDir.exists()) {
      await modelsDir.create(recursive: true);
    }

    final modelFile = File(p.join(modelsDir.path, 'facenet.tflite'));
    final stampFile = File(p.join(modelsDir.path, 'facenet.stamp'));

    if (!forceOverwrite &&
        await modelFile.exists() &&
        await modelFile.length() > 1024 &&
        await stampFile.exists() &&
        (await stampFile.readAsString()).trim() == modelAsset) {
      return modelFile;
    }

    final data = await rootBundle.load(modelAsset);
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
    if (!_initialized || _worker == null) {
      throw StateError(
        'FaceMatchService not initialized. Call init() first.',
      );
    }
  }

  /// Extracts a normalized embedding directly from a live NV21/BGRA camera
  /// frame using ML Kit's already-detected [faceBox] (in upright pixels).
  Future<List<double>> extractEmbeddingFromLiveFrame({
    required LiveFrame frame,
    required Rect faceBox,
  }) async {
    _ensureReady();
    return _worker!.embedLiveFrame(frame: frame, faceBox: faceBox);
  }

  /// Extracts a normalized embedding from upright encoded image bytes using
  /// ML Kit's already-detected [faceBox].
  Future<List<double>> extractEmbeddingFromImageBytes({
    required Uint8List imageBytes,
    required Rect faceBox,
  }) async {
    _ensureReady();
    return _worker!.embedImageBytes(imageBytes: imageBytes, faceBox: faceBox);
  }

  /// Loads all stored normalized embeddings for [employeeId].
  Future<List<List<double>>> getEmployeeEmbeddings(String employeeId) async {
    final db = await _ensureDbOpen();
    final rows = await db.query(
      'faces',
      columns: ['embedding'],
      where: 'id = ?',
      whereArgs: [employeeId],
      orderBy: 'created_at DESC',
    );
    return rows
        .map(
          (row) => l2Normalize(
            (jsonDecode(row['embedding'] as String) as List<dynamic>)
                .map((e) => (e as num).toDouble())
                .toList(),
          ),
        )
        .toList();
  }

  /// Stores a pre-computed embedding for [employeeId] and [imageId].
  Future<void> registerEmbedding({
    required String employeeId,
    required String employeeName,
    required String imageId,
    required List<double> embedding,
    bool replace = true,
  }) async {
    if (employeeId.trim().isEmpty) {
      throw ArgumentError('employeeId cannot be empty');
    }
    if (imageId.trim().isEmpty) {
      throw ArgumentError('imageId cannot be empty');
    }
    final db = await _ensureDbOpen();
    final normalized = l2Normalize(embedding);
    await db.insert(
      'faces',
      {
        'id': employeeId,
        'image_id': imageId,
        'name': employeeName,
        'embedding': jsonEncode(normalized),
        'created_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm:
          replace ? ConflictAlgorithm.replace : ConflictAlgorithm.abort,
    );
  }

  /// Check whether [employeeId] already has stored face records.
  Future<bool> isEmployeeRegistered(String employeeId) async {
    final db = await _ensureDbOpen();
    final result = await db.rawQuery(
      'SELECT COUNT(*) AS count FROM faces WHERE id = ?',
      [employeeId],
    );
    return (Sqflite.firstIntValue(result) ?? 0) > 0;
  }

  /// Check whether at least one employee face is registered.
  Future<bool> hasAnyRegisteredFaces() async {
    final db = await _ensureDbOpen();
    final result = await db.rawQuery('SELECT COUNT(*) AS count FROM faces');
    return (Sqflite.firstIntValue(result) ?? 0) > 0;
  }

  /// Delete all face records for an employee.
  Future<void> deleteEmployee(String employeeId) async {
    final db = await _ensureDbOpen();
    await db.delete('faces', where: 'id = ?', whereArgs: [employeeId]);
  }

  /// Dispose the background isolate and close the SQLite database.
  Future<void> dispose() async {
    await _worker?.close();
    _worker = null;
    await _db?.close();
    _db = null;
    _initialized = false;
  }

  // ─── Pure vector similarity helpers (unit-testable) ────────────────────────

  /// Cosine similarity between two vectors, returning 0.0 for empty/zero vectors.
  static double cosineSimilarity(List<double> a, List<double> b) {
    if (a.isEmpty || a.length != b.length) return 0.0;
    double dot = 0.0;
    double na = 0.0;
    double nb = 0.0;
    for (int i = 0; i < a.length; i++) {
      final va = a[i];
      final vb = b[i];
      dot += va * vb;
      na += va * va;
      nb += vb * vb;
    }
    final denom = math.sqrt(na) * math.sqrt(nb);
    if (denom <= 1e-12) return 0.0;
    return dot / denom;
  }

  /// Returns an L2-normalized copy of [vector].
  static List<double> l2Normalize(List<double> vector) {
    double sumSq = 0.0;
    for (final v in vector) {
      sumSq += v * v;
    }
    final norm = math.sqrt(sumSq);
    if (norm <= 1e-12) return List<double>.from(vector);
    return List<double>.generate(
      vector.length,
      (i) => vector[i] / norm,
      growable: false,
    );
  }

  /// Computes the L2-normalized centroid of multiple embeddings, or `null` if empty.
  static List<double>? computeCentroid(List<List<double>> embeddings) {
    if (embeddings.isEmpty) return null;
    final len = embeddings.first.length;
    if (len == 0) return null;

    final sum = List<double>.filled(len, 0.0);
    int count = 0;
    for (final emb in embeddings) {
      if (emb.length != len) continue;
      final norm = l2Normalize(emb);
      for (int i = 0; i < len; i++) {
        sum[i] += norm[i];
      }
      count++;
    }
    if (count == 0) return null;
    return l2Normalize(sum);
  }

  /// Computes the best cosine similarity of [probe] against all stored [targets]
  /// and optionally their precomputed [centroid].
  static double bestSimilarity(
    List<double> probe,
    List<List<double>> targets, {
    List<double>? centroid,
  }) {
    double best = -1.0;
    for (final target in targets) {
      final score = cosineSimilarity(probe, target);
      if (score > best) best = score;
    }
    if (centroid != null) {
      final centroidScore = cosineSimilarity(probe, centroid);
      if (centroidScore > best) best = centroidScore;
    }
    return best;
  }
}

// ─── Persistent background isolate worker ────────────────────────────────────

class _EmbedderWorker {
  final Isolate _isolate;
  final SendPort _commandPort;
  final ReceivePort _responsePort;
  final Map<int, Completer<List<double>>> _pending = {};
  Future<void> _queueTail = Future.value();
  int _nextJobId = 1;
  bool _closed = false;

  _EmbedderWorker._(
    this._isolate,
    this._commandPort,
    this._responsePort,
  ) {
    _responsePort.listen(_onResponse);
  }

  static Future<_EmbedderWorker> spawn(
    String modelPath, {
    int numThreads = 4,
  }) async {
    final initPort = ReceivePort();
    final responsePort = ReceivePort();
    final isolate = await Isolate.spawn(
      _workerEntry,
      {
        'initPort': initPort.sendPort,
        'responsePort': responsePort.sendPort,
        'modelPath': modelPath,
        'numThreads': numThreads,
      },
      debugName: 'FaceNetWorker',
    );

    final initResult = await initPort.first as Map<String, Object?>;
    initPort.close();

    if (initResult['ok'] != true) {
      responsePort.close();
      isolate.kill(priority: Isolate.immediate);
      throw Exception(initResult['error'] ?? 'Failed to initialize TFLite worker');
    }

    return _EmbedderWorker._(
      isolate,
      initResult['commandPort']! as SendPort,
      responsePort,
    );
  }

  Future<List<double>> embedLiveFrame({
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

  Future<List<double>> embedImageBytes({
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

  Future<List<double>> _enqueue(Map<String, Object?> payload) {
    if (_closed) {
      return Future.error(StateError('Embedder worker is closed.'));
    }
    final completer = Completer<List<double>>();
    _queueTail = _queueTail.then((_) async {
      if (_closed) {
        completer.completeError(StateError('Embedder worker is closed.'));
        return;
      }
      final jobId = _nextJobId++;
      _pending[jobId] = completer;
      payload['jobId'] = jobId;
      _commandPort.send(payload);
      try {
        await completer.future;
      } catch (_) {
        // Error already forwarded to caller via completer.
      }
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
      final raw = message['embedding'] as Float64List;
      completer.complete(raw.toList(growable: false));
    } else {
      completer.completeError(
        Exception(message['error'] ?? 'Embedding worker failed'),
      );
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('Embedder worker closed.'));
      }
    }
    _pending.clear();
    _commandPort.send({'type': 'close'});
    _responsePort.close();
    _isolate.kill(priority: Isolate.immediate);
  }
}

void _workerEntry(Map<String, Object?> args) {
  final initPort = args['initPort']! as SendPort;
  final responsePort = args['responsePort']! as SendPort;
  final modelPath = args['modelPath']! as String;
  final numThreads = args['numThreads']! as int;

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
      : (inputShape.length == 3 ? inputShape[0] : 112);

  final int embSize;
  if (outputShape.length == 2 && outputShape[0] == 1) {
    embSize = outputShape[1];
  } else if (outputShape.length == 2 && outputShape[1] == 1) {
    embSize = outputShape[0];
  } else if (outputShape.length == 1) {
    embSize = outputShape[0];
  } else {
    interpreter.close();
    initPort.send({
      'ok': false,
      'error': 'Unsupported FaceNet output shape: $outputShape',
    });
    return;
  }

  final floatInputBuffer = Float32List(inputSize * inputSize * 3);
  final uint8InputBuffer = inputType == TensorType.uint8
      ? Uint8List(inputSize * inputSize * 3)
      : null;
  final floatOutputBuffer =
      outputType == TensorType.float32 ? Float32List(embSize) : null;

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
          isNchw: isNchw,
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
          isNchw: isNchw,
          targetBuffer: floatInputBuffer,
        );
      }

      if (inputType == TensorType.uint8 && uint8InputBuffer != null) {
        for (int i = 0; i < floatInputBuffer.length; i++) {
          uint8InputBuffer[i] =
              (floatInputBuffer[i] * 128.0 + 127.5).round().clamp(0, 255);
        }
        inputTensor.setTo(uint8InputBuffer.buffer);
      } else {
        inputTensor.setTo(floatInputBuffer.buffer);
      }

      interpreter.invoke();

      final List<double> rawOutput;
      if (floatOutputBuffer != null) {
        outputTensor.copyTo(floatOutputBuffer.buffer);
        rawOutput = floatOutputBuffer;
      } else {
        final fallbackBuf = outputShape.length == 2
            ? List.generate(outputShape[0], (_) => List.filled(outputShape[1], 0.0))
            : List.filled(outputShape[0], 0.0);
        outputTensor.copyTo(fallbackBuf);
        rawOutput = outputShape.length == 2
            ? (fallbackBuf[0] as List)
                .map((e) => (e as num).toDouble())
                .toList()
            : (fallbackBuf as List)
                .map((e) => (e as num).toDouble())
                .toList();
      }

      final normalized = _l2NormalizeToFloat64(rawOutput);
      responsePort.send({
        'jobId': jobId,
        'ok': true,
        'embedding': normalized,
      });
    } catch (e) {
      responsePort.send({
        'jobId': jobId,
        'ok': false,
        'error': e.toString(),
      });
    }
  });
}

Float64List _l2NormalizeToFloat64(List<double> raw) {
  double sumSq = 0.0;
  for (int i = 0; i < raw.length; i++) {
    final v = raw[i];
    sumSq += v * v;
  }
  final norm = math.sqrt(sumSq);
  final out = Float64List(raw.length);
  if (norm <= 1e-12) {
    for (int i = 0; i < raw.length; i++) {
      out[i] = raw[i];
    }
    return out;
  }
  for (int i = 0; i < raw.length; i++) {
    out[i] = raw[i] / norm;
  }
  return out;
}
