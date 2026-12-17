import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../data/models/masjed_model.dart';
import 'package:islamic_app/core/widgets/custom_app_bar.dart';
import '../../data/repositories/nearest_msajed_repo.dart';
import '../cubit/nearest_msajed_cubit.dart';
import '../cubit/nearest_msajed_states.dart';

class NearestMasjedScreen extends StatefulWidget {
  const NearestMasjedScreen({super.key, this.repository});

  final NearestMsajedRepo? repository;

  @override
  State<NearestMasjedScreen> createState() => _NearestMasjedScreenState();
}

class _NearestMasjedScreenState extends State<NearestMasjedScreen> {
  final MapController _mapController = MapController();
  String? _selectedMosqueId;

  static const _primary = Color(0xFF143427);
  static const _gold = Color(0xFFC7A87A);

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _focusOnMosque(MasjedModel mosque) {
    setState(() => _selectedMosqueId = mosque.id);
    try {
      _mapController.move(LatLng(mosque.lat, mosque.lng), 18);
    } catch (_) {
      // الخريطة قد لا تكون جاهزة بعد.
    }
  }

  void _goToCurrentLocation(LatLng currentLocation) {
    try {
      _mapController.move(currentLocation, 16.5);
    } catch (_) {}
  }

  void _zoomBy(double delta) {
    try {
      final camera = _mapController.camera;
      final nextZoom = (camera.zoom + delta).clamp(5.0, 19.0);
      _mapController.move(camera.center, nextZoom);
    } catch (_) {}
  }

  void _clearSelection() {
    if (_selectedMosqueId == null) return;
    setState(() => _selectedMosqueId = null);
  }

  String _formatDistance(double meters) {
    if (meters < 1000) return '${meters.round()} م';
    return '${(meters / 1000).toStringAsFixed(1)} كم';
  }

  Future<void> _openWalkingDirections(
    BuildContext context,
    Position origin,
    MasjedModel mosque,
  ) async {
    final uri = Uri.https('www.openstreetmap.org', '/directions', {
      'engine': 'fossgis_osrm_foot',
      'route':
          '${origin.latitude},${origin.longitude};${mosque.lat},${mosque.lng}',
    });
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // The host device may not have a browser.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذّر فتح اتجاهات المشي.')));
    }
  }

  void _refresh(BuildContext context) {
    _clearSelection();
    context.read<NearestMasjedCubit>().getNearestMasjeds();
  }

  Future<void> _openLocationSettings(
    BuildContext context,
    MosqueFailureKind kind,
  ) async {
    try {
      final opened = kind == MosqueFailureKind.servicesDisabled
          ? await Geolocator.openLocationSettings()
          : await Geolocator.openAppSettings();
      if (opened) return;
    } catch (_) {
      // Some platforms do not expose settings through the app.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('افتح إعدادات الموقع من إعدادات الجهاز.')),
      );
    }
  }

  Widget _buildMap(
    BuildContext context,
    LatLng currentLocation,
    List<MasjedModel> mosques,
    bool isDark, {
    required bool fromGeoapify,
  }) {
    MasjedModel? selectedMosque;
    if (_selectedMosqueId != null) {
      for (final mosque in mosques) {
        if (mosque.id == _selectedMosqueId) {
          selectedMosque = mosque;
          break;
        }
      }
    }

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: currentLocation,
        initialZoom: 16.5,
        initialCameraFit: mosques.isEmpty
            ? null
            : CameraFit.coordinates(
                coordinates: [
                  currentLocation,
                  for (final mosque in mosques.take(5))
                    LatLng(mosque.lat, mosque.lng),
                ],
                padding: const EdgeInsets.fromLTRB(58, 52, 30, 45),
                maxZoom: 17,
              ),
        minZoom: 5,
        maxZoom: 19,
        backgroundColor: isDark
            ? const Color(0xFF1A1D21)
            : const Color(0xFFF2EADF),
        onTap: (_, __) => _clearSelection(),
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
      ),
      children: [
        TileLayer(
          // خرائط OpenStreetMap المجانية بدون أي مفتاح API، مع أسماء الشوارع
          // والأماكن. في الوضع الداكن نطبق فلتر ألوان مدمج في flutter_map.
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.zbooma.suhbah',
          tileBuilder: isDark ? darkModeTileBuilder : null,
        ),
        MarkerLayer(
          markers: [
            for (final mosque in mosques)
              Marker(
                point: LatLng(mosque.lat, mosque.lng),
                width: 48,
                height: 52,
                alignment: Alignment.topCenter,
                child: _MosqueMarker(
                  mosque: mosque,
                  selected: mosque.id == _selectedMosqueId,
                  isDark: isDark,
                  onTap: () => _focusOnMosque(mosque),
                ),
              ),
            Marker(
              point: currentLocation,
              width: 44,
              height: 44,
              child: const _CurrentLocationMarker(),
            ),
          ],
        ),
        // شريط العدّاد / المسجد المحدد أعلى الخريطة
        Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: selectedMosque == null
                  ? _MapInfoPill(
                      key: const ValueKey('count'),
                      isDark: isDark,
                      icon: Icons.mosque_rounded,
                      label: mosques.isEmpty
                          ? 'موقعك الحالي'
                          : '${mosques.length} مسجد قريب',
                    )
                  : _MapInfoPill(
                      key: ValueKey(selectedMosque.id),
                      isDark: isDark,
                      icon: Icons.location_on_rounded,
                      label: selectedMosque.name,
                      onTap: _clearSelection,
                      showClose: true,
                    ),
            ),
          ),
        ),
        // أزرار التحكم في الخريطة
        Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: _MapControls(
              isDark: isDark,
              onZoomIn: () => _zoomBy(1),
              onZoomOut: () => _zoomBy(-1),
              onMyLocation: () => _goToCurrentLocation(currentLocation),
            ),
          ),
        ),
        // حقوق الخرائط بشكل صغير وأنيق
        Align(
          alignment: Alignment.bottomRight,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xD91E2125)
                    : const Color(0xE6FFFCF7),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark
                      ? const Color(0x33FFFFFF)
                      : const Color(0x33143027),
                ),
              ),
              child: Directionality(
                textDirection: ui.TextDirection.ltr,
                child: Wrap(
                  spacing: 6,
                  children: [
                    if (fromGeoapify)
                      _attributionLink(
                        'Powered by Geoapify',
                        'https://www.geoapify.com/',
                        isDark,
                      ),
                    _attributionLink(
                      '© OpenStreetMap contributors',
                      'https://www.openstreetmap.org/copyright',
                      isDark,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _attributionLink(String label, String url, bool isDark) {
    return InkWell(
      onTap: () => launchUrl(Uri.parse(url)),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white70 : const Color(0xFF736152),
        ),
      ),
    );
  }

  Widget _buildMosqueCard(
    BuildContext context, {
    required MasjedModel mosque,
    required int index,
    required bool isDark,
  }) {
    final selected = mosque.id == _selectedMosqueId;
    final isNearest = index == 0;

    final cardColor = isDark
        ? (selected ? const Color(0xFF243B32) : const Color(0xFF282C32))
        : (selected ? const Color(0xFFF3F8F4) : Colors.white);
    final borderColor = selected
        ? (isDark ? const Color(0xFF81C784) : _primary)
        : (isDark ? const Color(0xFF383E46) : const Color(0xFFEADBCE));

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      margin: EdgeInsets.only(bottom: 10.h),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: borderColor, width: selected ? 1.6 : 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
            blurRadius: selected ? 12 : 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18.r),
          onTap: () => _focusOnMosque(mosque),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
            child: Row(
              children: [
                Container(
                  width: 46.r,
                  height: 46.r,
                  decoration: BoxDecoration(
                    gradient: isDark
                        ? const LinearGradient(
                            colors: [Color(0xFF2E7D5E), Color(0xFF1F5B44)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : const LinearGradient(
                            colors: [Color(0xFF1C4A37), _primary],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                    borderRadius: BorderRadius.circular(14.r),
                    boxShadow: [
                      BoxShadow(
                        color: _primary.withValues(alpha: 0.22),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.mosque_rounded,
                    color: Colors.white,
                    size: 22.sp,
                  ),
                ),
                SizedBox(width: 11.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              mosque.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.sp,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF38291D),
                              ),
                            ),
                          ),
                          if (isNearest) ...[
                            SizedBox(width: 6.w),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6.w,
                                vertical: 2.h,
                              ),
                              decoration: BoxDecoration(
                                color: _gold.withValues(
                                  alpha: isDark ? 0.25 : 0.22,
                                ),
                                borderRadius: BorderRadius.circular(8.r),
                              ),
                              child: Text(
                                'الأقرب',
                                style: TextStyle(
                                  fontSize: 9.sp,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? _gold
                                      : const Color(0xFF8A6424),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (mosque.vicinity.isNotEmpty) ...[
                        SizedBox(height: 3.h),
                        Text(
                          mosque.vicinity,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5.sp,
                            height: 1.35,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF736152),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox(width: 8.w),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 7.w,
                        vertical: 3.h,
                      ),
                      decoration: BoxDecoration(
                        color: (isDark ? const Color(0xFF81C784) : _primary)
                            .withValues(alpha: isDark ? 0.18 : 0.1),
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.near_me_rounded,
                            size: 11.sp,
                            color: isDark ? const Color(0xFF81C784) : _primary,
                          ),
                          SizedBox(width: 3.w),
                          Text(
                            _formatDistance(mosque.distanceMeters),
                            style: TextStyle(
                              fontSize: 10.5.sp,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? const Color(0xFF81C784)
                                  : _primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Icon(
                      Icons.chevron_left_rounded,
                      size: 20.sp,
                      color: isDark ? Colors.white38 : const Color(0xFFB9A998),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, Failure failure, bool isDark) {
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(24.r),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 84.r,
              height: 84.r,
              decoration: BoxDecoration(
                color: (isDark ? const Color(0xFF81C784) : _primary).withValues(
                  alpha: 0.12,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.location_off_rounded,
                size: 40.sp,
                color: isDark ? const Color(0xFF81C784) : _primary,
              ),
            ),
            SizedBox(height: 14.h),
            Text(
              failure.message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.sp,
                height: 1.5,
                color: isDark ? Colors.white70 : const Color(0xFF736152),
              ),
            ),
            SizedBox(height: 14.h),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: isDark ? const Color(0xFF2E7D5E) : _primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => _refresh(context),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('إعادة المحاولة'),
            ),
            if (failure.kind == MosqueFailureKind.servicesDisabled ||
                failure.kind == MosqueFailureKind.permissionBlocked)
              TextButton(
                onPressed: () => _openLocationSettings(context, failure.kind),
                child: Text(
                  failure.kind == MosqueFailureKind.servicesDisabled
                      ? 'إعدادات الموقع'
                      : 'إعدادات التطبيق',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccessState(
    BuildContext context,
    NearestMasjedSuccessState state,
    bool isDark,
  ) {
    final position = state.position;
    final currentLocation = LatLng(position.latitude, position.longitude);
    final mosques = state.masjeds;
    final selected = mosques
        .where((mosque) => mosque.id == _selectedMosqueId)
        .firstOrNull;

    return Column(
      children: [
        SizedBox(
          height: (MediaQuery.sizeOf(context).height * 0.4).clamp(120.0, 440.0),
          width: double.infinity,
          child: Padding(
            padding: EdgeInsets.fromLTRB(14.w, 8.h, 14.w, 0),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22.r),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.09),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22.r),
                child: _buildMap(
                  context,
                  currentLocation,
                  mosques,
                  isDark,
                  fromGeoapify: state.fromGeoapify,
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 6.h),
          child: Row(
            children: [
              Container(
                width: 4.w,
                height: 18.h,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF81C784) : _primary,
                  borderRadius: BorderRadius.circular(4.r),
                ),
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  'المساجد القريبة (${mosques.length})',
                  style: TextStyle(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : _primary,
                  ),
                ),
              ),
              if (selected != null)
                IconButton(
                  tooltip: 'اتجاهات المشي إلى ${selected.name}',
                  onPressed: () =>
                      _openWalkingDirections(context, position, selected),
                  icon: const Icon(Icons.directions_walk_rounded),
                ),
              IconButton(
                tooltip: 'تحديث الموقع والنتائج',
                onPressed: () => _refresh(context),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        if (mosques.isNotEmpty)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 18.w),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                position.accuracy > 150
                    ? 'موقعك تقريبي، والمسافات محسوبة بخط مستقيم'
                    : 'مرتبة بالأقرب · المسافات بخط مستقيم',
                style: TextStyle(
                  color: isDark ? Colors.white70 : const Color(0xFF736152),
                ),
              ),
            ),
          ),
        Expanded(
          child: mosques.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(16.r),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          state.searchFailure?.message ??
                              'لم نجد مساجد مسجّلة على الخريطة في نطاق ٥ كم.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF736152),
                          ),
                        ),
                        if (state.searchFailure != null)
                          TextButton(
                            onPressed: () => _refresh(context),
                            child: const Text('إعادة المحاولة'),
                          ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.symmetric(
                    horizontal: 14.w,
                    vertical: 4.h,
                  ),
                  itemCount: mosques.length,
                  itemBuilder: (context, index) {
                    return _buildMosqueCard(
                      context,
                      mosque: mosques[index],
                      index: index,
                      isDark: isDark,
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF1E2125)
          : const Color(0xFFFAF5ED),
      appBar: CustomAppBar(title: 'nearby_masjed'.tr(), showReciterIcon: false),
      body: BlocProvider(
        create: (context) {
          return NearestMasjedCubit(widget.repository ?? NearestMsajedRepo())
            ..getNearestMasjeds();
        },
        child: BlocBuilder<NearestMasjedCubit, NearestMasjedState>(
          builder: (context, state) {
            if (state is NearestMasjedErrorState) {
              return _buildErrorState(context, state.failure, isDark);
            } else if (state is NearestMasjedLoadingState) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(
                      color: isDark ? const Color(0xFF2E7D5E) : _primary,
                    ),
                    const SizedBox(height: 12),
                    const Text('جارٍ تحديد موقعك والبحث عن المساجد…'),
                  ],
                ),
              );
            } else if (state is NearestMasjedSuccessState) {
              return _buildSuccessState(context, state, isDark);
            }
            return const SizedBox();
          },
        ),
      ),
    );
  }
}

class _MosqueMarker extends StatelessWidget {
  const _MosqueMarker({
    required this.mosque,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final MasjedModel mosque;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final baseColor = selected
        ? const Color(0xFFC7A87A)
        : (isDark ? const Color(0xFF2E7D5E) : const Color(0xFF143427));
    final circleSize = selected ? 38.0 : 32.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 48,
        height: 52,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Positioned(
              bottom: 2,
              child: Transform.rotate(
                angle: math.pi / 4,
                child: Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: baseColor,
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: circleSize,
              height: circleSize,
              decoration: BoxDecoration(
                color: baseColor,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: baseColor.withValues(alpha: 0.35),
                    blurRadius: selected ? 12 : 7,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Icon(
                Icons.mosque_rounded,
                color: selected ? const Color(0xFF38291D) : Colors.white,
                size: selected ? 19 : 16,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CurrentLocationMarker extends StatelessWidget {
  const _CurrentLocationMarker();

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      triggerMode: TooltipTriggerMode.tap,
      message: 'موقعي الحالي',
      child: Center(
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: const Color(0xFF2F80ED).withValues(alpha: 0.18),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Container(
              width: 13,
              height: 13,
              decoration: const BoxDecoration(
                color: Color(0xFF2F80ED),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MapInfoPill extends StatelessWidget {
  const _MapInfoPill({
    super.key,
    required this.isDark,
    required this.icon,
    required this.label,
    this.onTap,
    this.showClose = false,
  });

  final bool isDark;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool showClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 190),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xF2282C32) : const Color(0xF5FFFCF7),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? const Color(0x55383E46) : const Color(0x66EADBCE),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: isDark
                    ? const Color(0xFF81C784)
                    : const Color(0xFF143427),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF38291D),
                  ),
                ),
              ),
              if (showClose) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: isDark ? Colors.white60 : const Color(0xFF8C7A6B),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MapControls extends StatelessWidget {
  const _MapControls({
    required this.isDark,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onMyLocation,
  });

  final bool isDark;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onMyLocation;

  @override
  Widget build(BuildContext context) {
    final iconColor = isDark ? Colors.white : const Color(0xFF143427);
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xF2282C32) : const Color(0xF5FFFCF7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0x55383E46) : const Color(0x66EADBCE),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _controlButton(
            icon: Icons.add_rounded,
            tooltip: 'تكبير',
            color: iconColor,
            onTap: onZoomIn,
          ),
          _divider(),
          _controlButton(
            icon: Icons.remove_rounded,
            tooltip: 'تصغير',
            color: iconColor,
            onTap: onZoomOut,
          ),
          _divider(),
          _controlButton(
            icon: Icons.my_location_rounded,
            tooltip: 'موقعي الحالي',
            color: isDark ? const Color(0xFF81C784) : const Color(0xFF143427),
            onTap: onMyLocation,
          ),
        ],
      ),
    );
  }

  Widget _divider() => Container(
    width: 20,
    height: 1,
    color: isDark ? const Color(0x55383E46) : const Color(0x55EADBCE),
  );

  Widget _controlButton({
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(icon, size: 20, color: color),
        ),
      ),
    );
  }
}
