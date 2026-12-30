import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import '../../helpers/app_constant.dart';
import '../models/location_history.dart';

enum LocationIssue {
  ready,
  gpsDisabled,
  permissionDenied,
  permissionDeniedForever,
  backgroundLocationRequired,
  notificationDenied,
  batteryOptimizationActive,
}

class LocationGateResult {
  final LocationIssue issue;
  final bool gpsEnabled;
  final bool foregroundGranted;
  final bool backgroundGranted;
  final bool notificationGranted;
  final bool batteryOptimizationIgnored;
  final String title;
  final String message;
  final String primaryActionLabel;

  const LocationGateResult({
    required this.issue,
    required this.gpsEnabled,
    required this.foregroundGranted,
    required this.backgroundGranted,
    required this.notificationGranted,
    required this.batteryOptimizationIgnored,
    required this.title,
    required this.message,
    required this.primaryActionLabel,
  });

  bool get isReady => issue == LocationIssue.ready;

  factory LocationGateResult.ready({
    bool gpsEnabled = true,
    bool foregroundGranted = true,
    bool backgroundGranted = true,
    bool notificationGranted = true,
    bool batteryOptimizationIgnored = true,
  }) {
    return LocationGateResult(
      issue: LocationIssue.ready,
      gpsEnabled: gpsEnabled,
      foregroundGranted: foregroundGranted,
      backgroundGranted: backgroundGranted,
      notificationGranted: notificationGranted,
      batteryOptimizationIgnored: batteryOptimizationIgnored,
      title: 'Location Ready',
      message: 'All required location & background tracking permissions are active.',
      primaryActionLabel: 'Continue',
    );
  }
}

class OfficeGeofenceCheckResult {
  final bool enforced;
  final bool withinRadius;
  final double? distanceMeters;
  final double allowedRadiusMeters;
  final double? officeLatitude;
  final double? officeLongitude;

  const OfficeGeofenceCheckResult({
    required this.enforced,
    required this.withinRadius,
    this.distanceMeters,
    required this.allowedRadiusMeters,
    this.officeLatitude,
    this.officeLongitude,
  });
}

/// Handles GPS location capture, reverse geocoding, office geofence checking,
/// and forceful foreground + background ("Allow all the time") permission
/// enforcement.
class LocationService {
  static const MethodChannel _androidChannel =
      MethodChannel('com.omjaycargo.android/location_tracking');

  static final RegExp _plusCodePattern =
      RegExp(r'^[23456789CFGHJMPQRVWX]{4,8}\+[23456789CFGHJMPQRVWX]{2,}$');

  final Future<LocationGateResult> Function({
    required bool requireAlways,
    required bool requireNotification,
    required bool requireBatteryUnrestricted,
  })? _gateOverride;

  final Future<LocationGateResult> Function({
    required bool requireAlways,
    required bool requireNotification,
    required bool requireBatteryUnrestricted,
  })? _inspectOverride;

  final Future<CapturedLocation> Function()? _captureOverride;

  LocationService({
    Future<LocationGateResult> Function({
      required bool requireAlways,
      required bool requireNotification,
      required bool requireBatteryUnrestricted,
    })? gateOverride,
    Future<LocationGateResult> Function({
      required bool requireAlways,
      required bool requireNotification,
      required bool requireBatteryUnrestricted,
    })? inspectOverride,
    Future<CapturedLocation> Function()? captureOverride,
  })  : _gateOverride = gateOverride,
        _inspectOverride = inspectOverride,
        _captureOverride = captureOverride;

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;
  bool get _isIOS => !kIsWeb && Platform.isIOS;

  /// Evaluates whether [currentLatitude]/[currentLongitude] is within
  /// [allowedRadiusMeters] of the office coordinates when [requiresOfficeGeofence]
  /// is true (`staff_type == "backoffice"`).
  static OfficeGeofenceCheckResult evaluateOfficeGeofence({
    required bool requiresOfficeGeofence,
    required double? officeLatitude,
    required double? officeLongitude,
    required double allowedRadiusMeters,
    required double currentLatitude,
    required double currentLongitude,
  }) {
    final effectiveRadius = allowedRadiusMeters > 0 ? allowedRadiusMeters : 100.0;
    if (!requiresOfficeGeofence ||
        officeLatitude == null ||
        officeLongitude == null ||
        (officeLatitude == 0.0 && officeLongitude == 0.0)) {
      return OfficeGeofenceCheckResult(
        enforced: false,
        withinRadius: true,
        allowedRadiusMeters: effectiveRadius,
        officeLatitude: officeLatitude,
        officeLongitude: officeLongitude,
      );
    }

    final distance = haversineDistanceMeters(
      currentLatitude,
      currentLongitude,
      officeLatitude,
      officeLongitude,
    );
    return OfficeGeofenceCheckResult(
      enforced: true,
      withinRadius: distance <= effectiveRadius,
      distanceMeters: distance,
      allowedRadiusMeters: effectiveRadius,
      officeLatitude: officeLatitude,
      officeLongitude: officeLongitude,
    );
  }

  Future<Map<String, bool>> _getAndroidPermissionFlags() async {
    if (!_isAndroid) {
      return const {
        'foregroundGranted': true,
        'backgroundGranted': true,
        'notificationGranted': true,
        'batteryOptimizationIgnored': true,
      };
    }
    try {
      final raw = await _androidChannel
          .invokeMapMethod<dynamic, dynamic>('checkPermissionsStatus');
      return {
        'foregroundGranted': raw?['foregroundGranted'] == true,
        'backgroundGranted': raw?['backgroundGranted'] == true,
        'notificationGranted': raw?['notificationGranted'] == true,
        'batteryOptimizationIgnored':
            raw?['batteryOptimizationIgnored'] == true,
      };
    } catch (_) {
      final perm = await Geolocator.checkPermission();
      return {
        'foregroundGranted': perm == LocationPermission.whileInUse ||
            perm == LocationPermission.always,
        'backgroundGranted': perm == LocationPermission.always,
        'notificationGranted': true,
        'batteryOptimizationIgnored': true,
      };
    }
  }

  /// Non-prompting inspection of current GPS & permission state.
  Future<LocationGateResult> inspectPermissionStatus({
    bool requireAlways = true,
    bool requireNotification = true,
    bool requireBatteryUnrestricted = true,
  }) async {
    final inspectOverride = _inspectOverride;
    if (inspectOverride != null) {
      return inspectOverride(
        requireAlways: requireAlways,
        requireNotification: requireNotification,
        requireBatteryUnrestricted: requireBatteryUnrestricted,
      );
    }

    if (!_isAndroid && !_isIOS) {
      return LocationGateResult.ready();
    }

    final gpsEnabled = await Geolocator.isLocationServiceEnabled();
    final perm = await Geolocator.checkPermission();
    final androidFlags = await _getAndroidPermissionFlags();

    final fgGranted = _isAndroid
        ? (androidFlags['foregroundGranted'] ?? false) ||
            perm == LocationPermission.whileInUse ||
            perm == LocationPermission.always
        : (perm == LocationPermission.whileInUse ||
            perm == LocationPermission.always);
    final bgGranted = !requireAlways ||
        (_isAndroid
            ? (androidFlags['backgroundGranted'] ?? false) ||
                perm == LocationPermission.always
            : perm == LocationPermission.always);
    final notifGranted = !requireNotification ||
        !_isAndroid ||
        (androidFlags['notificationGranted'] ?? false);
    final batteryOk = !requireBatteryUnrestricted ||
        !_isAndroid ||
        (androidFlags['batteryOptimizationIgnored'] ?? false);

    return _buildResult(
      gpsEnabled: gpsEnabled,
      locationPermission: perm,
      fgGranted: fgGranted,
      bgGranted: bgGranted,
      notifGranted: notifGranted,
      batteryOk: batteryOk,
      requireAlways: requireAlways,
      requireNotification: requireNotification,
      requireBatteryUnrestricted: requireBatteryUnrestricted,
    );
  }

  /// Forcefully verifies and requests all required permissions:
  /// 1. Device GPS / Location services enabled
  /// 2. Foreground location (`whileInUse` / `always`)
  /// 3. Background location (`always` / "Allow all the time")
  /// 4. Notification permission (Android 13+ foreground service requirement)
  /// 5. Unrestricted battery / ignore battery optimizations (Android)
  Future<LocationGateResult> ensureForcefulLocationReady({
    bool requireAlways = true,
    bool requireNotification = true,
    bool requireBatteryUnrestricted = true,
  }) async {
    final gateOverride = _gateOverride;
    if (gateOverride != null) {
      return gateOverride(
        requireAlways: requireAlways,
        requireNotification: requireNotification,
        requireBatteryUnrestricted: requireBatteryUnrestricted,
      );
    }

    if (!_isAndroid && !_isIOS) {
      return LocationGateResult.ready();
    }

    final gpsEnabled = await Geolocator.isLocationServiceEnabled();
    if (!gpsEnabled) {
      return _buildResult(
        gpsEnabled: false,
        locationPermission: await Geolocator.checkPermission(),
        fgGranted: false,
        bgGranted: false,
        notifGranted: false,
        batteryOk: false,
        requireAlways: requireAlways,
        requireNotification: requireNotification,
        requireBatteryUnrestricted: requireBatteryUnrestricted,
      );
    }

    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    final fgGranted = perm == LocationPermission.whileInUse ||
        perm == LocationPermission.always;
    if (!fgGranted) {
      return _buildResult(
        gpsEnabled: true,
        locationPermission: perm,
        fgGranted: false,
        bgGranted: false,
        notifGranted: false,
        batteryOk: false,
        requireAlways: requireAlways,
        requireNotification: requireNotification,
        requireBatteryUnrestricted: requireBatteryUnrestricted,
      );
    }

    var bgGranted = !requireAlways || perm == LocationPermission.always;
    if (requireAlways && !bgGranted) {
      if (_isAndroid) {
        try {
          bgGranted = (await _androidChannel.invokeMethod<bool>(
                'requestBackgroundLocation',
              )) ==
              true;
        } catch (_) {}
      } else {
        perm = await Geolocator.requestPermission();
        bgGranted = perm == LocationPermission.always;
      }
      if (!bgGranted) {
        perm = await Geolocator.checkPermission();
        bgGranted = perm == LocationPermission.always;
      }
      if (!bgGranted) {
        return _buildResult(
          gpsEnabled: true,
          locationPermission: perm,
          fgGranted: true,
          bgGranted: false,
          notifGranted: false,
          batteryOk: false,
          requireAlways: requireAlways,
          requireNotification: requireNotification,
          requireBatteryUnrestricted: requireBatteryUnrestricted,
        );
      }
    }

    var notifGranted = !requireNotification || !_isAndroid;
    if (requireNotification && _isAndroid) {
      final flags = await _getAndroidPermissionFlags();
      notifGranted = flags['notificationGranted'] ?? false;
      if (!notifGranted) {
        try {
          notifGranted = (await _androidChannel.invokeMethod<bool>(
                'requestNotificationPermission',
              )) ==
              true;
        } catch (_) {}
      }
      if (!notifGranted) {
        return _buildResult(
          gpsEnabled: true,
          locationPermission: perm,
          fgGranted: true,
          bgGranted: bgGranted,
          notifGranted: false,
          batteryOk: false,
          requireAlways: requireAlways,
          requireNotification: requireNotification,
          requireBatteryUnrestricted: requireBatteryUnrestricted,
        );
      }
    }

    var batteryOk = !requireBatteryUnrestricted || !_isAndroid;
    if (requireBatteryUnrestricted && _isAndroid) {
      final flags = await _getAndroidPermissionFlags();
      batteryOk = flags['batteryOptimizationIgnored'] ?? false;
      if (!batteryOk) {
        try {
          batteryOk = (await _androidChannel.invokeMethod<bool>(
                'requestIgnoreBatteryOptimizations',
              )) ==
              true;
        } catch (_) {}
      }
    }

    return _buildResult(
      gpsEnabled: true,
      locationPermission: perm,
      fgGranted: true,
      bgGranted: bgGranted,
      notifGranted: notifGranted,
      batteryOk: batteryOk,
      requireAlways: requireAlways,
      requireNotification: requireNotification,
      requireBatteryUnrestricted: requireBatteryUnrestricted,
    );
  }

  LocationGateResult _buildResult({
    required bool gpsEnabled,
    required LocationPermission locationPermission,
    required bool fgGranted,
    required bool bgGranted,
    required bool notifGranted,
    required bool batteryOk,
    required bool requireAlways,
    required bool requireNotification,
    required bool requireBatteryUnrestricted,
  }) {
    if (!gpsEnabled) {
      return LocationGateResult(
        issue: LocationIssue.gpsDisabled,
        gpsEnabled: false,
        foregroundGranted: fgGranted,
        backgroundGranted: bgGranted,
        notificationGranted: notifGranted,
        batteryOptimizationIgnored: batteryOk,
        title: 'Turn On GPS Location',
        message:
            'Device GPS / Location Services must be turned ON for attendance clock-in, clock-out, and route tracking.',
        primaryActionLabel: 'Enable GPS',
      );
    }

    if (!fgGranted) {
      if (locationPermission == LocationPermission.deniedForever) {
        return LocationGateResult(
          issue: LocationIssue.permissionDeniedForever,
          gpsEnabled: true,
          foregroundGranted: false,
          backgroundGranted: false,
          notificationGranted: notifGranted,
          batteryOptimizationIgnored: batteryOk,
          title: 'Location Permission Required',
          message:
              'Location access is permanently denied. Open App Settings -> Permissions -> Location and allow location access.',
          primaryActionLabel: 'Open App Settings',
        );
      }
      return LocationGateResult(
        issue: LocationIssue.permissionDenied,
        gpsEnabled: true,
        foregroundGranted: false,
        backgroundGranted: false,
        notificationGranted: notifGranted,
        batteryOptimizationIgnored: batteryOk,
        title: 'Location Permission Required',
        message:
            'Please allow location access to record your exact position on Clock-In & Clock-Out.',
        primaryActionLabel: 'Grant Location',
      );
    }

    if (requireAlways && !bgGranted) {
      return LocationGateResult(
        issue: LocationIssue.backgroundLocationRequired,
        gpsEnabled: true,
        foregroundGranted: true,
        backgroundGranted: false,
        notificationGranted: notifGranted,
        batteryOptimizationIgnored: batteryOk,
        title: 'Background Location Mandatory',
        message:
            'Background location tracking is mandatory during duty hours (every 200m / 30 min).\n\nTap "Allow All The Time" below and choose "Allow all the time" in Location settings.',
        primaryActionLabel: 'Allow All The Time',
      );
    }

    if (requireNotification && _isAndroid && !notifGranted) {
      return LocationGateResult(
        issue: LocationIssue.notificationDenied,
        gpsEnabled: true,
        foregroundGranted: true,
        backgroundGranted: bgGranted,
        notificationGranted: false,
        batteryOptimizationIgnored: batteryOk,
        title: 'Notification Permission Required',
        message:
            'Android requires notification permission to keep background GPS tracking active while you are on duty.',
        primaryActionLabel: 'Allow Notifications',
      );
    }

    if (requireBatteryUnrestricted && _isAndroid && !batteryOk) {
      return LocationGateResult(
        issue: LocationIssue.batteryOptimizationActive,
        gpsEnabled: true,
        foregroundGranted: true,
        backgroundGranted: bgGranted,
        notificationGranted: notifGranted,
        batteryOptimizationIgnored: false,
        title: 'Disable Battery Optimization',
        message:
            'Allow unrestricted background battery usage so the OS does not pause GPS updates during your shift.',
        primaryActionLabel: 'Allow Unrestricted',
      );
    }

    return LocationGateResult.ready(
      gpsEnabled: gpsEnabled,
      foregroundGranted: fgGranted,
      backgroundGranted: bgGranted,
      notificationGranted: notifGranted,
      batteryOptimizationIgnored: batteryOk,
    );
  }

  /// Resolves the actionable system page for a given [LocationIssue].
  Future<void> openResolutionForIssue(LocationIssue issue) async {
    switch (issue) {
      case LocationIssue.gpsDisabled:
        await Geolocator.openLocationSettings();
      case LocationIssue.permissionDenied:
        final perm = await Geolocator.requestPermission();
        if (perm == LocationPermission.deniedForever) {
          await Geolocator.openAppSettings();
        }
      case LocationIssue.permissionDeniedForever:
        await Geolocator.openAppSettings();
      case LocationIssue.backgroundLocationRequired:
        if (_isAndroid) {
          final granted = (await _androidChannel
                  .invokeMethod<bool>('requestBackgroundLocation')) ==
              true;
          if (!granted) {
            await Geolocator.openAppSettings();
          }
        } else {
          await Geolocator.openAppSettings();
        }
      case LocationIssue.notificationDenied:
        if (_isAndroid) {
          final granted = (await _androidChannel
                  .invokeMethod<bool>('requestNotificationPermission')) ==
              true;
          if (!granted) {
            await Geolocator.openAppSettings();
          }
        } else {
          await Geolocator.openAppSettings();
        }
      case LocationIssue.batteryOptimizationActive:
        if (_isAndroid) {
          final granted = (await _androidChannel
                  .invokeMethod<bool>('requestIgnoreBatteryOptimizations')) ==
              true;
          if (!granted) {
            await Geolocator.openAppSettings();
          }
        }
      case LocationIssue.ready:
        break;
    }
  }

  /// Captures a high-accuracy GPS position and reverse-geocodes it into a
  /// readable address string (falling back to formatted coordinates offline).
  Future<CapturedLocation> captureCurrentLocation() async {
    final captureOverride = _captureOverride;
    if (captureOverride != null) {
      return captureOverride();
    }

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('GPS Location is disabled. Please turn on Location.');
    }

    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: _buildPositionSettings(),
      );
    } catch (_) {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        final age = DateTime.now().difference(last.timestamp);
        if (age.inMinutes <= 5) {
          position = last;
        }
      }
      if (position == null) {
        rethrow;
      }
    }

    final address = await reverseGeocodeAddress(
      position.latitude,
      position.longitude,
    );

    return CapturedLocation(
      latitude: position.latitude,
      longitude: position.longitude,
      address: address,
      capturedAt: DateTime.now(),
      accuracyMeters: position.accuracy,
    );
  }

  LocationSettings _buildPositionSettings() {
    if (_isAndroid) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 20),
      );
    }
    if (_isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 20),
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 20),
    );
  }

  /// Formats a human-readable address for ([latitude], [longitude]), falling
  /// back to Google Geocoding API using [Constant.googleMapKey] and then to
  /// `"lat, lng"` if geocoding fails or returns no address.
  Future<String> reverseGeocodeAddress(
    double latitude,
    double longitude,
  ) async {
    try {
      final placemarks = await Geocoding()
          .placemarkFromCoordinates(latitude, longitude)
          .timeout(const Duration(seconds: 6));
      if (placemarks.isNotEmpty) {
        final formatted = formatPlacemark(placemarks.first);
        if (formatted.isNotEmpty) return formatted;
      }
    } catch (_) {}

    final mapKey = Constant().mapKey.trim();
    if (mapKey.isNotEmpty) {
      try {
        final res = await Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 4),
            receiveTimeout: const Duration(seconds: 4),
          ),
        ).get<Map<String, dynamic>>(
          'https://maps.googleapis.com/maps/api/geocode/json',
          queryParameters: {
            'latlng': '$latitude,$longitude',
            'key': mapKey,
          },
        );
        final results = res.data?['results'];
        if (results is List && results.isNotEmpty && results.first is Map) {
          final formatted =
              (results.first as Map)['formatted_address']?.toString().trim() ??
                  '';
          if (formatted.isNotEmpty) return formatted;
        }
      } catch (_) {}
    }

    return '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';
  }

  /// Formats a [Placemark] into a concise street/area/city string, stripping
  /// empty parts, duplicates, and raw Google Plus Codes when better labels exist.
  static String formatPlacemark(Placemark place) {
    final candidates = <String>[
      place.street ?? '',
      place.subLocality ?? '',
      place.locality ?? '',
      place.administrativeArea ?? '',
    ];

    final cleaned = <String>[];
    for (final raw in candidates) {
      final part = raw.trim();
      if (part.isEmpty) continue;
      if (part.toLowerCase() == 'unnamed road') continue;
      if (_plusCodePattern.hasMatch(part)) continue;
      final alreadyIncluded = cleaned.any(
        (existing) =>
            existing.toLowerCase() == part.toLowerCase() ||
            existing.toLowerCase().contains(part.toLowerCase()),
      );
      if (!alreadyIncluded) {
        cleaned.add(part);
      }
      if (cleaned.length >= 3) break;
    }

    if (cleaned.isEmpty) {
      final fallbackName = (place.name ?? '').trim();
      if (fallbackName.isNotEmpty && !_plusCodePattern.hasMatch(fallbackName)) {
        return fallbackName;
      }
    }

    return cleaned.join(', ');
  }
}
