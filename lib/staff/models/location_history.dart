import 'dart:convert';
import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';

double? _toDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

int? _toInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

DateTime? _parseTimestamp(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  if (value is! String) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;

  // Handle "yyyy-MM-dd HH:mm:ss" directly as local time.
  final localMatch = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})(?::(\d{2}))?$',
  ).firstMatch(trimmed);
  if (localMatch != null) {
    return DateTime(
      int.parse(localMatch.group(1)!),
      int.parse(localMatch.group(2)!),
      int.parse(localMatch.group(3)!),
      int.parse(localMatch.group(4)!),
      int.parse(localMatch.group(5)!),
      localMatch.group(6) != null ? int.parse(localMatch.group(6)!) : 0,
    );
  }

  final parsed = DateTime.tryParse(trimmed);
  if (parsed != null) return parsed.isUtc ? parsed.toLocal() : parsed;
  return null;
}

/// Pure-Dart Haversine distance between two WGS-84 coordinates in meters.
double haversineDistanceMeters(
  double lat1,
  double lng1,
  double lat2,
  double lng2,
) {
  const earthRadiusMeters = 6371000.0;
  final dLat = _degToRad(lat2 - lat1);
  final dLng = _degToRad(lng2 - lng1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_degToRad(lat1)) *
          math.cos(_degToRad(lat2)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return earthRadiusMeters * c;
}

double _degToRad(double deg) => deg * (math.pi / 180.0);

/// Captured live GPS coordinate + reverse-geocoded address used on clock-in,
/// clock-out, and periodic location updates.
class CapturedLocation {
  final double latitude;
  final double longitude;
  final String address;
  final DateTime capturedAt;
  final double? accuracyMeters;

  const CapturedLocation({
    required this.latitude,
    required this.longitude,
    required this.address,
    required this.capturedAt,
    this.accuracyMeters,
  });

  String get formattedCoordinates =>
      '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

  String get apiRecordedAt =>
      DateFormat('yyyy-MM-dd HH:mm:ss').format(capturedAt);
}

/// Single GPS waypoint returned inside
/// `GET /api/attendance/location-history/{employee_id}?date=YYYY-MM-DD`.
class LocationPoint {
  final int? id;
  final String employeeId;
  final double latitude;
  final double longitude;
  final String? address;
  final DateTime? recordedAt;
  final double? distanceKm;
  final String? type;

  const LocationPoint({
    this.id,
    this.employeeId = '',
    required this.latitude,
    required this.longitude,
    this.address,
    this.recordedAt,
    this.distanceKm,
    this.type,
  });

  LatLng get latLng => LatLng(latitude, longitude);

  String get displayAddress {
    final trimmed = address?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    return '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';
  }

  String get formattedTime =>
      recordedAt != null ? DateFormat('h:mm a').format(recordedAt!) : '--:--';

  String get formattedCoordinates =>
      '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

  factory LocationPoint.fromJson(Map<String, dynamic> json) {
    final lat = _toDouble(json['latitude'] ?? json['lat']) ?? 0.0;
    final lng =
        _toDouble(json['longitude'] ?? json['lng'] ?? json['lon']) ?? 0.0;
    final rawAddress =
        (json['address'] ?? json['location'] ?? json['location_address'])
            ?.toString()
            .trim();
    final recorded = _parseTimestamp(
      json['recorded_at'] ??
          json['recordedAt'] ??
          json['timestamp'] ??
          json['created_at'],
    );

    return LocationPoint(
      id: _toInt(json['id']),
      employeeId: (json['employee_id'] ?? json['employeeId'] ?? '').toString(),
      latitude: lat,
      longitude: lng,
      address: (rawAddress != null && rawAddress.isNotEmpty) ? rawAddress : null,
      recordedAt: recorded,
      distanceKm: _toDouble(
        json['distance_km'] ?? json['segment_km'] ?? json['distance'],
      ),
      type: (json['type'] ?? json['event'] ?? json['source'])?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        if (employeeId.isNotEmpty) 'employee_id': employeeId,
        'latitude': latitude,
        'longitude': longitude,
        if (address != null) 'address': address,
        if (recordedAt != null)
          'recorded_at': DateFormat('yyyy-MM-dd HH:mm:ss').format(recordedAt!),
        if (distanceKm != null) 'distance_km': distanceKm,
        if (type != null) 'type': type,
      };
}

/// Daily GPS route + total KM response for
/// `GET /api/attendance/location-history/{employee_id}?date=YYYY-MM-DD`.
class DailyLocationHistory {
  final String date;
  final double totalDistanceKm;
  final List<LocationPoint> points;

  const DailyLocationHistory({
    required this.date,
    required this.totalDistanceKm,
    required this.points,
  });

  /// Uses server-reported `total_distance_km` when > 0, or computes Haversine
  /// route distance across chronologically ordered points as fallback.
  double get effectiveTotalDistanceKm {
    if (totalDistanceKm > 0) return totalDistanceKm;
    return computedDistanceKm;
  }

  double get computedDistanceKm {
    if (points.length < 2) return 0.0;
    var totalMeters = 0.0;
    for (var i = 1; i < points.length; i++) {
      final prev = points[i - 1];
      final curr = points[i];
      totalMeters += haversineDistanceMeters(
        prev.latitude,
        prev.longitude,
        curr.latitude,
        curr.longitude,
      );
    }
    return totalMeters / 1000.0;
  }

  String get formattedDistanceKm =>
      '${effectiveTotalDistanceKm.toStringAsFixed(2)} km';

  factory DailyLocationHistory.fromJson(
    Map<String, dynamic> json, {
    String fallbackDate = '',
  }) {
    final rawData = json['data'];
    final List<dynamic> rawList;
    if (rawData is List) {
      rawList = rawData;
    } else if (rawData is Map && rawData['locations'] is List) {
      rawList = rawData['locations'] as List;
    } else if (rawData is Map && rawData['points'] is List) {
      rawList = rawData['points'] as List;
    } else if (json['locations'] is List) {
      rawList = json['locations'] as List;
    } else {
      rawList = const [];
    }

    final parsedPoints = rawList
        .whereType<Map>()
        .map((e) => LocationPoint.fromJson(Map<String, dynamic>.from(e)))
        .where((p) => p.latitude != 0.0 || p.longitude != 0.0)
        .toList();

    parsedPoints.sort((a, b) {
      final aTime = a.recordedAt;
      final bTime = b.recordedAt;
      if (aTime != null && bTime != null) {
        final cmp = aTime.compareTo(bTime);
        if (cmp != 0) return cmp;
      }
      return (a.id ?? 0).compareTo(b.id ?? 0);
    });

    final rawTotal = _toDouble(
          json['total_distance_km'] ??
              json['totalDistanceKm'] ??
              (rawData is Map ? rawData['total_distance_km'] : null),
        ) ??
        0.0;

    return DailyLocationHistory(
      date: (json['date']?.toString().trim().isNotEmpty ?? false)
          ? json['date'].toString().trim()
          : fallbackDate,
      totalDistanceKm: rawTotal,
      points: parsedPoints,
    );
  }

  static DailyLocationHistory empty(String date) => DailyLocationHistory(
        date: date,
        totalDistanceKm: 0.0,
        points: const [],
      );

  @override
  String toString() => jsonEncode({
        'date': date,
        'total_distance_km': totalDistanceKm,
        'points': points.length,
      });
}
