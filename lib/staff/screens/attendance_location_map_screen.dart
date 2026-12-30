import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../../helpers/app_constant.dart';
import '../models/clock_in_record.dart';
import '../models/location_history.dart';
import '../services/firestore_service.dart';
import '../widgets/staff_ui.dart';

typedef RouteMapWidgetBuilder = Widget Function(
  BuildContext context,
  List<LocationPoint> points,
  int? selectedIndex,
  void Function(int index) onSelectPoint,
);

/// Displays the daily GPS route on Google Maps (configured with [Constant.mapKey]),
/// covered KM summary, and waypoint timeline for a single attendance date from
/// `GET /api/attendance/location-history/{id}`.
class AttendanceLocationMapScreen extends StatefulWidget {
  final String employeeId;
  final String date;
  final ClockInRecord? attendanceRecord;
  final FirestoreService? firestoreService;
  final DailyLocationHistory? initialHistory;
  final RouteMapWidgetBuilder? mapBuilderOverride;

  const AttendanceLocationMapScreen({
    super.key,
    required this.employeeId,
    required this.date,
    this.attendanceRecord,
    this.firestoreService,
    this.initialHistory,
    this.mapBuilderOverride,
  });

  @override
  State<AttendanceLocationMapScreen> createState() =>
      _AttendanceLocationMapScreenState();
}

class _AttendanceLocationMapScreenState
    extends State<AttendanceLocationMapScreen> {
  static const LatLng _defaultCenter = LatLng(22.3039, 70.8022);
  static const Color _stitchDarkSheet = Color(0xFF1A222D);
  static const Color _stitchSurfaceContainer = Color(0xFFF4F6F5);
  static const Color _stitchNavyTint = Color(0xFFE9F1FF);
  static const Color _stitchOutlineVariant = Color(0xFFD9DDE2);
  static const Color _stitchTextBlack = Color(0xFF000000);
  static const Color _stitchTextMuted = Color(0xFF666666);

  late final FirestoreService _firestore;
  final String _mapApiKey = Constant().mapKey;
  GoogleMapController? _mapController;
  int _loadRequestId = 0;

  DailyLocationHistory? _history;
  bool _loading = true;
  String? _error;
  int? _selectedPointIndex;
  MapType _mapType = MapType.normal;

  @override
  void initState() {
    super.initState();
    _firestore = widget.firestoreService ?? FirestoreService();

    if (widget.initialHistory != null) {
      _history = widget.initialHistory;
      _loading = false;
      if (widget.initialHistory!.points.isNotEmpty) {
        _selectedPointIndex = 0;
      }
    } else {
      _loadLocationHistory();
    }
  }

  @override
  void dispose() {
    _disposeMapController();
    super.dispose();
  }

  void _disposeMapController() {
    final ctrl = _mapController;
    _mapController = null;
    if (ctrl == null) return;
    try {
      ctrl.dispose();
    } catch (_) {}
  }

  Future<void> _safeAnimateCamera(CameraUpdate update) async {
    final ctrl = _mapController;
    if (!mounted || ctrl == null) return;
    try {
      await ctrl.animateCamera(update);
    } catch (e) {
      debugPrint('RouteMap camera update skipped: $e');
    }
  }

  Future<void> _loadLocationHistory() async {
    final requestId = ++_loadRequestId;
    _disposeMapController();
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      debugPrint(
        'RouteMap loading history for employee=${widget.employeeId}, date=${widget.date}',
      );
      final result = await _firestore.loadDailyLocationHistory(
        widget.employeeId,
        date: widget.date,
      );
      if (!mounted || requestId != _loadRequestId) return;
      debugPrint(
        'RouteMap loaded ${result.points.length} points, distance=${result.effectiveTotalDistanceKm} km',
      );
      setState(() {
        _history = result;
        _loading = false;
        _selectedPointIndex = result.points.isNotEmpty ? 0 : null;
      });
      if (result.points.isNotEmpty && _mapController != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fitAllPoints());
      }
    } catch (e) {
      debugPrint('RouteMap failed to load location history: $e');
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load location history: $e';
      });
    }
  }

  double _displayedDistanceKm(DailyLocationHistory history) {
    final apiKm = history.effectiveTotalDistanceKm;
    if (apiKm > 0) return apiKm;
    return widget.attendanceRecord?.totalDistanceKm ?? 0.0;
  }

  LatLngBounds _computeBounds(List<LocationPoint> points) {
    var minLat = points.first.latitude;
    var maxLat = points.first.latitude;
    var minLng = points.first.longitude;
    var maxLng = points.first.longitude;

    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }

    return LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );
  }

  Future<void> _fitAllPoints() async {
    final ctrl = _mapController;
    final points = _history?.points ?? const <LocationPoint>[];
    if (!mounted || ctrl == null || points.isEmpty) return;

    if (points.length == 1) {
      await _safeAnimateCamera(
        CameraUpdate.newLatLngZoom(points.first.latLng, 15.5),
      );
      return;
    }

    final bounds = _computeBounds(points);
    if (bounds.northeast.latitude == bounds.southwest.latitude &&
        bounds.northeast.longitude == bounds.southwest.longitude) {
      await _safeAnimateCamera(
        CameraUpdate.newLatLngZoom(points.first.latLng, 15.5),
      );
      return;
    }

    try {
      await ctrl.animateCamera(CameraUpdate.newLatLngBounds(bounds, 56));
    } catch (e) {
      debugPrint('RouteMap bounds fit fallback ($e)');
      await _safeAnimateCamera(
        CameraUpdate.newLatLngZoom(points.first.latLng, 14.0),
      );
    }
  }

  Future<void> _focusPoint(int index) async {
    final points = _history?.points ?? const <LocationPoint>[];
    if (index < 0 || index >= points.length) return;
    setState(() => _selectedPointIndex = index);

    final ctrl = _mapController;
    if (ctrl != null) {
      await _safeAnimateCamera(
        CameraUpdate.newLatLngZoom(points[index].latLng, 16.0),
      );
      if (!mounted || _mapController != ctrl) return;
      try {
        await ctrl.showMarkerInfoWindow(MarkerId('point_$index'));
      } catch (e) {
        debugPrint('RouteMap infoWindow skipped: $e');
      }
    }
  }

  String _formatHeaderDate() {
    final parsed = DateTime.tryParse(widget.date.trim());
    if (parsed != null) {
      return DateFormat('EEE, d MMM y').format(parsed);
    }
    return widget.date;
  }

  String _segmentLabel(List<LocationPoint> points, int index) {
    if (index == 0) return 'Start point';
    final explicitKm = points[index].distanceKm;
    final meters = explicitKm != null && explicitKm > 0
        ? explicitKm * 1000.0
        : haversineDistanceMeters(
            points[index - 1].latitude,
            points[index - 1].longitude,
            points[index].latitude,
            points[index].longitude,
          );
    if (meters >= 1000) {
      return '+${(meters / 1000.0).toStringAsFixed(2)} km from prev';
    }
    return '+${meters.round()} m from prev';
  }

  Set<Marker> _buildMarkers(List<LocationPoint> points) {
    final markers = <Marker>{};
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      final isFirst = i == 0;
      final isLast = i == points.length - 1 && points.length > 1;
      final hue = isFirst
          ? BitmapDescriptor.hueGreen
          : isLast
              ? BitmapDescriptor.hueRed
              : BitmapDescriptor.hueAzure;
      final titlePrefix = isFirst
          ? 'Start'
          : isLast
              ? 'End'
              : 'Stop #${i + 1}';

      markers.add(
        Marker(
          markerId: MarkerId('point_$i'),
          position: point.latLng,
          icon: BitmapDescriptor.defaultMarkerWithHue(hue),
          infoWindow: InfoWindow(
            title: '$titlePrefix • ${point.formattedTime}',
            snippet: point.displayAddress,
          ),
          onTap: () => _focusPoint(i),
        ),
      );
    }
    return markers;
  }

  Set<Polyline> _buildPolylines(List<LocationPoint> points) {
    if (points.length < 2) return const {};
    return {
      Polyline(
        polylineId: const PolylineId('route_outline'),
        points: points.map((p) => p.latLng).toList(growable: false),
        width: 8,
        color: Colors.white,
      ),
      Polyline(
        polylineId: const PolylineId('route_path'),
        points: points.map((p) => p.latLng).toList(growable: false),
        width: 5,
        color: AppColors.secoundPrimary,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final history = _history;
    final points = history?.points ?? const <LocationPoint>[];

    return Scaffold(
      backgroundColor: _stitchSurfaceContainer,
      body: Column(
        children: [
          // Compact Dark Top Bar
          Container(
            color: _stitchDarkSheet,
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.paddingOf(context).top + 12,
              16,
              8,
            ),
            child: Row(
              children: [
                OmJayStitchHeaderCircleButton(
                  icon: Icons.arrow_back,
                  tooltip: 'Back',
                  onTap: () => Navigator.maybePop(context),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Route & Distance Map',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      height: 1.2,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const SizedBox(width: 36),
              ],
            ),
          ),

          if (_loading)
            const Expanded(
              child: Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            )
          else if (_error != null)
            Expanded(
              child: OmJayStitchCenteredPane(
                onRefresh: _loadLocationHistory,
                child: OmJayBottomAccentCard(
                  accentColor: AppColors.errorColor,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.cloud_off,
                        size: 56,
                        color: AppColors.errorColor,
                      ),
                      const SizedBox(height: 12),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        style: omJayPrimaryButtonStyle(),
                        onPressed: _loadLocationHistory,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else ...[
            // Upper Dark Band + KM Summary Card
            Container(
              color: _stitchDarkSheet,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: _buildSummaryHeader(history!),
            ),

            // Interactive Map Hero + Overlapping Elevated Bottom Sheet
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final maxH = constraints.maxHeight;
                  final mapHeight = (maxH * 0.44).clamp(165.0, 290.0);
                  final sheetTop =
                      (mapHeight - 22).clamp(120.0, (maxH - 120.0).clamp(120.0, maxH));
                  return Stack(
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: mapHeight,
                        child: _buildMapArea(points),
                      ),
                      Positioned.fill(
                        top: sheetTop,
                        child: _buildBottomStopsSheet(points),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryHeader(DailyLocationHistory history) {
    final km = _displayedDistanceKm(history);
    final kmText = '${km.toStringAsFixed(2)} km';
    final rec = widget.attendanceRecord;
    final inStr = (rec != null && rec.hasClockIn)
        ? DateFormat('h:mm a').format(rec.clockedAt)
        : null;
    final outStr = rec?.clockOutAt != null
        ? DateFormat('h:mm a').format(rec!.clockOutAt!)
        : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _stitchOutlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.calendar_today,
                size: 16,
                color: AppColors.secoundPrimary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _formatHeaderDate(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.secoundPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (inStr != null)
                Text(
                  outStr != null ? '$inStr - $outStr' : 'In: $inStr',
                  style: const TextStyle(
                    color: _stitchTextMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: _stitchSurfaceContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _stitchOutlineVariant),
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _stitchNavyTint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.route,
                      size: 22,
                      color: AppColors.secoundPrimary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'Total Distance Covered',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _stitchTextMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 1),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            kmText,
                            style: const TextStyle(
                              color: AppColors.secoundPrimary,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              height: 1.15,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 1,
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                    color: _stitchOutlineVariant,
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'GPS Stops',
                        style: TextStyle(
                          color: _stitchTextMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${history.points.length}',
                        style: const TextStyle(
                          color: AppColors.bookingStatusSettled,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          height: 1.15,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapArea(List<LocationPoint> points) {
    return Stack(
      children: [
        Positioned.fill(child: _buildMap(points)),
        if (_mapApiKey.isEmpty)
          Positioned(
            top: 10,
            left: 12,
            right: points.isNotEmpty ? 58 : 12,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.amber.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Google Maps API key missing in app_constant.dart',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        if (points.isEmpty)
          Positioned(
            left: 16,
            right: 16,
            bottom: 32,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.white.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _stitchOutlineVariant),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.location_searching,
                    color: AppColors.primary,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No GPS route points recorded for this date yet.',
                      style: TextStyle(
                        color: _stitchTextBlack,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (points.isNotEmpty)
          Positioned(
            right: 12,
            top: 10,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MapActionBtn(
                  icon: _mapType == MapType.normal
                      ? Icons.layers_outlined
                      : Icons.map_outlined,
                  tooltip:
                      _mapType == MapType.normal ? 'Satellite View' : 'Map View',
                  iconColor: AppColors.secoundPrimary,
                  onTap: () => setState(() {
                    _mapType = _mapType == MapType.normal
                        ? MapType.hybrid
                        : MapType.normal;
                  }),
                ),
                const SizedBox(height: 6),
                _MapActionBtn(
                  icon: Icons.fit_screen,
                  tooltip: 'Fit Route',
                  iconColor: AppColors.secoundPrimary,
                  onTap: _fitAllPoints,
                ),
                const SizedBox(height: 6),
                _MapActionBtn(
                  icon: Icons.add,
                  tooltip: 'Zoom In',
                  iconColor: _stitchTextBlack,
                  onTap: () => _safeAnimateCamera(CameraUpdate.zoomIn()),
                ),
                const SizedBox(height: 6),
                _MapActionBtn(
                  icon: Icons.remove,
                  tooltip: 'Zoom Out',
                  iconColor: _stitchTextBlack,
                  onTap: () => _safeAnimateCamera(CameraUpdate.zoomOut()),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildMap(List<LocationPoint> points) {
    final override = widget.mapBuilderOverride;
    if (override != null) {
      return override(context, points, _selectedPointIndex, _focusPoint);
    }

    final initialCenter =
        points.isNotEmpty ? points.first.latLng : _defaultCenter;

    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: initialCenter,
        zoom: points.isNotEmpty ? 14.0 : 12.0,
      ),
      mapType: _mapType,
      markers: _buildMarkers(points),
      polylines: _buildPolylines(points),
      myLocationEnabled: false,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: true,
      compassEnabled: true,
      onMapCreated: (controller) {
        if (!mounted) {
          controller.dispose();
          return;
        }
        _mapController = controller;
        debugPrint(
          'RouteMap onMapCreated (${points.length} points, keyConfigured=${_mapApiKey.isNotEmpty})',
        );
        if (points.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _fitAllPoints());
        }
      },
    );
  }

  Widget _buildBottomStopsSheet(List<LocationPoint> points) {
    final checkpointLabel =
        '${points.length} ${points.length == 1 ? 'Checkpoint' : 'Checkpoints'}';

    return Material(
      color: AppColors.white,
      elevation: 10,
      shadowColor: Colors.black.withValues(alpha: 0.22),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          // Sheet Drag Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _stitchOutlineVariant,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          // Section Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'GPS STOPS TIMELINE',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _stitchTextBlack,
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                Text(
                  checkpointLabel,
                  style: const TextStyle(
                    color: _stitchTextMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _buildStopsTimeline(points)),
        ],
      ),
    );
  }

  Widget _buildStopsTimeline(List<LocationPoint> points) {
    if (points.isEmpty) {
      return OmJayStitchCenteredPane(
        onRefresh: _loadLocationHistory,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.route_outlined,
              size: 40,
              color: AppColors.extraLightGrey,
            ),
            SizedBox(height: 8),
            Text(
              'No location breadcrumbs recorded on this date.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _stitchTextMuted,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadLocationHistory,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        itemCount: points.length,
        itemBuilder: (context, i) {
          final isFirst = i == 0;
          final isLast = i == points.length - 1;
          final borderSide = const BorderSide(color: _stitchOutlineVariant);
          return Container(
            padding: EdgeInsets.fromLTRB(
              16,
              isFirst ? 16 : 0,
              16,
              isLast ? 16 : 0,
            ),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.vertical(
                top: isFirst ? const Radius.circular(16) : Radius.zero,
                bottom: isLast ? const Radius.circular(16) : Radius.zero,
              ),
              border: Border(
                left: borderSide,
                right: borderSide,
                top: isFirst ? borderSide : BorderSide.none,
                bottom: isLast ? borderSide : BorderSide.none,
              ),
            ),
            child: _buildTimelineRow(points, i),
          );
        },
      ),
    );
  }

  Widget _buildTimelineRow(List<LocationPoint> points, int index) {
    final p = points[index];
    final isFirst = index == 0;
    final isLast = index == points.length - 1;
    final isEndMarker = isLast && points.length > 1;
    final isSelected = _selectedPointIndex == index;

    final Color accent = isFirst
        ? AppColors.bookingStatusSettled
        : isEndMarker
            ? AppColors.errorColor
            : AppColors.secoundPrimary;
    final String roleLabel = isFirst
        ? 'Start Point'
        : isEndMarker
            ? 'End Point'
            : 'Stop #${index + 1}';
    final String badgeText = isFirst
        ? 'S'
        : isEndMarker
            ? 'E'
            : '${index + 1}';
    final String coordLine = index == 0
        ? p.formattedCoordinates
        : '${_segmentLabel(points, index)} · ${p.formattedCoordinates}';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _focusPoint(index),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    badgeText,
                    style: const TextStyle(
                      color: AppColors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: _stitchOutlineVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                margin: EdgeInsets.only(bottom: isLast ? 0 : 12),
                padding: isSelected && points.length > 1
                    ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
                    : EdgeInsets.zero,
                decoration: isSelected && points.length > 1
                    ? BoxDecoration(
                        color: accent.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(10),
                      )
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            roleLabel,
                            style: TextStyle(
                              color: accent,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          p.formattedTime,
                          style: TextStyle(
                            color: accent,
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      p.displayAddress,
                      style: const TextStyle(
                        color: AppColors.secoundPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      coordLine,
                      style: const TextStyle(
                        color: _stitchTextMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapActionBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color iconColor;
  final VoidCallback onTap;

  const _MapActionBtn({
    required this.icon,
    required this.tooltip,
    this.iconColor = AppColors.secoundPrimary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      elevation: 3,
      shadowColor: Colors.black.withValues(alpha: 0.16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Color(0xFFD9DDE2)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, size: 18, color: iconColor),
          ),
        ),
      ),
    );
  }
}

// =========================================================================
// Old Route & Distance Map UI kept commented for reference:
//
// class _OldAttendanceLocationMapScreenState {
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: AppColors.allScreenBGColor,
//       appBar: omJayStaffAppBar(
//         context,
//         title: 'Route & Distance Map',
//       ),
//       body: _loading
//           ? const Center(
//               child: CircularProgressIndicator(color: AppColors.primary),
//             )
//           : _error != null
//               ? Center(
//                   child: Padding(
//                     padding: const EdgeInsets.all(24),
//                     child: OmJayBottomAccentCard(
//                       accentColor: AppColors.errorColor,
//                       child: Column(
//                         mainAxisSize: MainAxisSize.min,
//                         children: [
//                           const Icon(
//                             Icons.cloud_off,
//                             size: 56,
//                             color: AppColors.errorColor,
//                           ),
//                           const SizedBox(height: 12),
//                           Text(_error!, textAlign: TextAlign.center),
//                           const SizedBox(height: 16),
//                           FilledButton.icon(
//                             style: omJayPrimaryButtonStyle(),
//                             onPressed: _loadLocationHistory,
//                             icon: const Icon(Icons.refresh),
//                             label: const Text('Retry'),
//                           ),
//                         ],
//                       ),
//                     ),
//                   ),
//                 )
//               : Column(
//                   children: [
//                     Padding(
//                       padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
//                       child: _buildSummaryHeader(history!),
//                     ),
//                     Expanded(
//                       flex: 5,
//                       child: Padding(
//                         padding: const EdgeInsets.symmetric(horizontal: 14),
//                         child: ClipRRect(
//                           borderRadius: BorderRadius.circular(16),
//                           child: Container(
//                             decoration: BoxDecoration(
//                               border: Border.all(
//                                 color: AppColors.secoundPrimary
//                                     .withValues(alpha: 0.3),
//                                 width: 1.4,
//                               ),
//                               borderRadius: BorderRadius.circular(16),
//                             ),
//                             child: Stack(
//                               children: [
//                                 _buildMap(points),
//                                 ...
//                               ],
//                             ),
//                           ),
//                         ),
//                       ),
//                     ),
//                     const SizedBox(height: 10),
//                     Expanded(
//                       flex: 4,
//                       child: _buildStopsTimeline(points),
//                     ),
//                   ],
//                 ),
//     );
//   }
//
//   Widget _buildOldSummaryHeader(DailyLocationHistory history) {
//     return OmJayBottomAccentCard(
//       accentColor: AppColors.secoundPrimary,
//       padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
//       child: ...
//     );
//   }
//
//   Widget _buildOldStopsTimeline(List<LocationPoint> points) {
//     return RefreshIndicator(
//       color: AppColors.primary,
//       onRefresh: _loadLocationHistory,
//       child: ListView.separated(
//         physics: const AlwaysScrollableScrollPhysics(),
//         padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
//         itemCount: points.length,
//         separatorBuilder: (_, __) => const SizedBox(height: 8),
//         itemBuilder: (context, i) => ...
//       ),
//     );
//   }
// }
// =========================================================================
