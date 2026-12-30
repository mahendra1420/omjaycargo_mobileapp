import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/app_url.dart';
import '../models/location_history.dart';
import 'firestore_service.dart';
import 'location_service.dart';

class BackgroundTrackingStatus {
  final bool isTracking;
  final String? employeeId;
  final String? dateKey;
  final DateTime? lastSentAt;
  final double? lastSentLat;
  final double? lastSentLng;
  final String? lastSentAddress;
  final int sentCount;
  final int pendingCount;
  final String? lastError;
  final bool serviceRunning;

  const BackgroundTrackingStatus({
    required this.isTracking,
    this.employeeId,
    this.dateKey,
    this.lastSentAt,
    this.lastSentLat,
    this.lastSentLng,
    this.lastSentAddress,
    this.sentCount = 0,
    this.pendingCount = 0,
    this.lastError,
    this.serviceRunning = false,
  });

  factory BackgroundTrackingStatus.inactive() =>
      const BackgroundTrackingStatus(isTracking: false);

  factory BackgroundTrackingStatus.fromMap(Map<dynamic, dynamic> map) {
    final lastMs = map['lastSentAtMs'];
    DateTime? lastSentAt;
    if (lastMs is int && lastMs > 0) {
      lastSentAt = DateTime.fromMillisecondsSinceEpoch(lastMs);
    } else if (lastMs is num && lastMs > 0) {
      lastSentAt = DateTime.fromMillisecondsSinceEpoch(lastMs.toInt());
    }

    double? toOptDouble(dynamic v) {
      if (v is num) {
        final d = v.toDouble();
        return d.isNaN ? null : d;
      }
      return null;
    }

    return BackgroundTrackingStatus(
      isTracking: map['isTracking'] == true,
      employeeId: map['employeeId']?.toString(),
      dateKey: map['dateKey']?.toString(),
      lastSentAt: lastSentAt,
      lastSentLat: toOptDouble(map['lastSentLat']),
      lastSentLng: toOptDouble(map['lastSentLng']),
      lastSentAddress: map['lastSentAddress']?.toString(),
      sentCount: (map['sentCount'] is num) ? (map['sentCount'] as num).toInt() : 0,
      pendingCount:
          (map['pendingCount'] is num) ? (map['pendingCount'] as num).toInt() : 0,
      lastError: map['lastError']?.toString(),
      serviceRunning: map['serviceRunning'] == true,
    );
  }
}

/// Manages persistent background GPS tracking (every **200 meters** OR
/// **30 minutes**, whichever comes first) during an active staff shift.
///
/// On Android, delegates to the native `LocationTrackingService` foreground
/// service (`com.omjaycargo.android/location_tracking`) so location updates
/// continue reliably in the background, with screen off, after task removal,
/// and across device reboots. On iOS, runs a background-enabled Geolocator
/// stream + 30-minute fallback timer.
class BackgroundLocationService {
  BackgroundLocationService._internal();
  static final BackgroundLocationService instance =
      BackgroundLocationService._internal();

  static const double distanceThresholdMeters = 200.0;
  static const Duration timeThreshold = Duration(minutes: 30);

  static const MethodChannel _channel =
      MethodChannel('com.omjaycargo.android/location_tracking');

  static const _kIosTracking = 'omjay_ios_loc_tracking';
  static const _kIosEmpId = 'omjay_ios_loc_emp_id';
  static const _kIosDateKey = 'omjay_ios_loc_date_key';
  static const _kIosLastLat = 'omjay_ios_loc_last_lat';
  static const _kIosLastLng = 'omjay_ios_loc_last_lng';
  static const _kIosLastAtMs = 'omjay_ios_loc_last_at_ms';
  static const _kIosLastAddr = 'omjay_ios_loc_last_addr';
  static const _kIosSentCount = 'omjay_ios_loc_sent_count';

  StreamSubscription<Position>? _iosStreamSub;
  Timer? _iosPeriodicTimer;
  bool _iosSending = false;

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;
  bool get _isIOS => !kIsWeb && Platform.isIOS;

  /// Pure-Dart trigger evaluation for periodic GPS location updates:
  /// Returns `true` when no baseline has been recorded yet, OR the employee
  /// moved at least [distanceThresholdMeters] (200 m), OR at least
  /// [timeThreshold] (30 min) elapsed since the last recorded update.
  static bool shouldSendLocationUpdate({
    required double? lastLat,
    required double? lastLng,
    required DateTime? lastSentAt,
    required double currentLat,
    required double currentLng,
    required DateTime now,
    double distanceThresholdMeters = distanceThresholdMeters,
    Duration timeThreshold = timeThreshold,
  }) {
    if (lastSentAt == null || lastLat == null || lastLng == null) {
      return true;
    }
    if (lastLat.isNaN || lastLng.isNaN) {
      return true;
    }
    final elapsed = now.difference(lastSentAt);
    if (elapsed >= timeThreshold) {
      return true;
    }
    final movedMeters = haversineDistanceMeters(
      lastLat,
      lastLng,
      currentLat,
      currentLng,
    );
    return movedMeters >= distanceThresholdMeters;
  }

  /// Starts (or updates) background GPS tracking for [employeeId].
  Future<void> startTracking({
    required String employeeId,
    required String dateKey,
    double? initialLat,
    double? initialLng,
    String? initialAddress,
    DateTime? startedAt,
  }) async {
    final cleanId = employeeId.trim();
    if (cleanId.isEmpty) return;

    if (_isAndroid) {
      try {
        await _channel.invokeMethod('startTracking', {
          'employeeId': cleanId,
          'dateKey': dateKey,
          'endpointUrl': AppUrl.attendanceLocation,
          if (initialLat != null) 'initialLat': initialLat,
          if (initialLng != null) 'initialLng': initialLng,
          if (initialAddress != null) 'initialAddress': initialAddress,
          'startedAtMs': (startedAt ?? DateTime.now()).millisecondsSinceEpoch,
          'distanceMeters': distanceThresholdMeters,
          'intervalMs': timeThreshold.inMilliseconds,
        });
      } catch (e) {
        debugPrint('Failed to start native background location service: $e');
      }
      return;
    }

    if (_isIOS) {
      await _startIosTracking(
        employeeId: cleanId,
        dateKey: dateKey,
        initialLat: initialLat,
        initialLng: initialLng,
        initialAddress: initialAddress,
        startedAt: startedAt,
      );
    }
  }

  /// Stops active background GPS tracking (called on Clock-Out or Sign-Out).
  Future<void> stopTracking() async {
    if (_isAndroid) {
      try {
        await _channel.invokeMethod('stopTracking');
      } catch (e) {
        debugPrint('Failed to stop native background location service: $e');
      }
      return;
    }

    if (_isIOS) {
      await _stopIosTracking();
    }
  }

  /// Requests an immediate location check & pending queue flush.
  Future<void> syncNow() async {
    if (_isAndroid) {
      try {
        await _channel.invokeMethod('syncNow');
      } catch (e) {
        debugPrint('Failed to trigger native location sync: $e');
      }
      return;
    }

    if (_isIOS) {
      await _evaluateIosHeartbeat(forceCheck: true);
    }
  }

  /// Evaluates current location against the 200m / 30min threshold and uploads
  /// immediately if moved `>= 200m` or `>= 30min` elapsed (without forcing
  /// stationary duplicate points).
  Future<void> checkLocationIfNeeded() async {
    if (_isAndroid) {
      try {
        await _channel.invokeMethod('checkLocationNow');
      } catch (e) {
        debugPrint('Failed to check native location delta: $e');
      }
      return;
    }

    if (_isIOS) {
      await _evaluateIosHeartbeat(forceCheck: false);
    }
  }

  /// Returns current tracking state & last sent breadcrumb info.
  Future<BackgroundTrackingStatus> getStatus() async {
    if (_isAndroid) {
      try {
        final raw = await _channel.invokeMapMethod<dynamic, dynamic>('getStatus');
        if (raw != null) {
          return BackgroundTrackingStatus.fromMap(raw);
        }
      } catch (e) {
        debugPrint('Failed to query background location status: $e');
      }
      return BackgroundTrackingStatus.inactive();
    }

    if (_isIOS) {
      final prefs = await SharedPreferences.getInstance();
      final isTracking = prefs.getBool(_kIosTracking) ?? false;
      final lastMs = prefs.getInt(_kIosLastAtMs) ?? 0;
      return BackgroundTrackingStatus(
        isTracking: isTracking,
        employeeId: prefs.getString(_kIosEmpId),
        dateKey: prefs.getString(_kIosDateKey),
        lastSentAt:
            lastMs > 0 ? DateTime.fromMillisecondsSinceEpoch(lastMs) : null,
        lastSentLat: prefs.getDouble(_kIosLastLat),
        lastSentLng: prefs.getDouble(_kIosLastLng),
        lastSentAddress: prefs.getString(_kIosLastAddr),
        sentCount: prefs.getInt(_kIosSentCount) ?? 0,
      );
    }

    return BackgroundTrackingStatus.inactive();
  }

  Future<void> _startIosTracking({
    required String employeeId,
    required String dateKey,
    double? initialLat,
    double? initialLng,
    String? initialAddress,
    DateTime? startedAt,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kIosTracking, true);
    await prefs.setString(_kIosEmpId, employeeId);
    await prefs.setString(_kIosDateKey, dateKey);
    if (initialLat != null && initialLng != null) {
      await prefs.setDouble(_kIosLastLat, initialLat);
      await prefs.setDouble(_kIosLastLng, initialLng);
      await prefs.setInt(
        _kIosLastAtMs,
        (startedAt ?? DateTime.now()).millisecondsSinceEpoch,
      );
      if (initialAddress != null) {
        await prefs.setString(_kIosLastAddr, initialAddress);
      }
    }

    await _iosStreamSub?.cancel();
    _iosPeriodicTimer?.cancel();

    _iosStreamSub = Geolocator.getPositionStream(
      locationSettings: AppleSettings(
        accuracy: LocationAccuracy.high,
        activityType: ActivityType.otherNavigation,
        distanceFilter: 20,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      ),
    ).listen(
      (position) => _handleIosPosition(position),
      onError: (e) => debugPrint('iOS location stream error: $e'),
    );

    _iosPeriodicTimer = Timer.periodic(
      const Duration(minutes: 2),
      (_) => _evaluateIosHeartbeat(forceCheck: false),
    );
  }

  Future<void> _stopIosTracking() async {
    await _iosStreamSub?.cancel();
    _iosStreamSub = null;
    _iosPeriodicTimer?.cancel();
    _iosPeriodicTimer = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kIosTracking, false);
    await prefs.remove(_kIosLastLat);
    await prefs.remove(_kIosLastLng);
    await prefs.remove(_kIosLastAtMs);
    await prefs.remove(_kIosLastAddr);
    await prefs.remove(_kIosSentCount);
  }

  Future<void> _evaluateIosHeartbeat({required bool forceCheck}) async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_kIosTracking) ?? false)) return;
    final lastMs = prefs.getInt(_kIosLastAtMs) ?? 0;
    final elapsed = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(lastMs),
    );
    if (forceCheck || lastMs == 0 || elapsed >= const Duration(minutes: 2)) {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: AppleSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: const Duration(seconds: 15),
          ),
        );
        await _handleIosPosition(pos, forceSend: forceCheck);
      } catch (e) {
        debugPrint('iOS heartbeat location error: $e');
      }
    }
  }

  Future<void> _handleIosPosition(
    Position pos, {
    bool forceSend = false,
  }) async {
    if (_iosSending) return;
    _iosSending = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!(prefs.getBool(_kIosTracking) ?? false)) return;
      final empId = prefs.getString(_kIosEmpId) ?? '';
      if (empId.isEmpty) return;

      final lastLat = prefs.getDouble(_kIosLastLat);
      final lastLng = prefs.getDouble(_kIosLastLng);
      final lastMs = prefs.getInt(_kIosLastAtMs) ?? 0;
      final lastSentAt =
          lastMs > 0 ? DateTime.fromMillisecondsSinceEpoch(lastMs) : null;
      final now = DateTime.now();

      final shouldSend = forceSend ||
          shouldSendLocationUpdate(
            lastLat: lastLat,
            lastLng: lastLng,
            lastSentAt: lastSentAt,
            currentLat: pos.latitude,
            currentLng: pos.longitude,
            now: now,
          );
      if (!shouldSend) return;

      final address = await LocationService().reverseGeocodeAddress(
        pos.latitude,
        pos.longitude,
      );
      await FirestoreService().submitLocationUpdate(
        employeeId: empId,
        latitude: pos.latitude,
        longitude: pos.longitude,
        address: address,
        recordedAt: now,
      );
      await prefs.setDouble(_kIosLastLat, pos.latitude);
      await prefs.setDouble(_kIosLastLng, pos.longitude);
      await prefs.setInt(_kIosLastAtMs, now.millisecondsSinceEpoch);
      await prefs.setString(_kIosLastAddr, address);
      await prefs.setInt(
        _kIosSentCount,
        (prefs.getInt(_kIosSentCount) ?? 0) + 1,
      );
    } catch (e) {
      debugPrint('iOS send location update error: $e');
    } finally {
      _iosSending = false;
    }
  }
}
