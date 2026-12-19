import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:islamic_app/core/constants/app_text_styles.dart';
import 'package:islamic_app/core/theme/app_scroll_behavior.dart';
import '../../data/models/prayer_times_model.dart';
import '../cubit/prayer_cubit.dart';
import '../widgets/home_header_widget.dart';
import '../widgets/home_loading_shimmer.dart';
import '../widgets/home_prayer_card.dart';
import '../widgets/home_quran_reading_card.dart';
import '../widgets/home_quick_dhikr_card.dart';
import '../widgets/home_quick_actions_grid.dart';

class MainHomeViewBody extends StatelessWidget {
  const MainHomeViewBody({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      color: isDark ? const Color(0xFF1E2125) : const Color(0xFFFAF5ED),
      child: BlocConsumer<PrayerCubit, PrayerState>(
        listener: (context, state) {
          if (state is PrayerError && state.lastSuccessfulState == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.wifi_off, color: Colors.white),
                    SizedBox(width: 12.w),
                    Expanded(child: Text(state.message)),
                  ],
                ),
                backgroundColor: Colors.red,
                duration: const Duration(seconds: 4),
                action: SnackBarAction(
                  label: 'حاول مرة أخرى',
                  textColor: Colors.white,
                  onPressed: () {
                    context.read<PrayerCubit>().loadPrayerTimes();
                  },
                ),
              ),
            );
          } else if (state is PrayerError && state.lastSuccessfulState != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('فشل التحديث. يتم عرض آخر بيانات محفوظة'),
                backgroundColor: Colors.orange,
                duration: Duration(seconds: 2),
              ),
            );
          }
        },
        builder: (context, state) {
          if (state is PrayerLoading) {
            return const HomeLoadingShimmer();
          }

          if (state is PrayerError && state.lastSuccessfulState == null) {
            return _buildErrorWidget(context, state.message);
          }

          PrayerLoaded? loadedData;
          if (state is PrayerLoaded) {
            loadedData = state;
          } else if (state is PrayerRefreshing) {
            loadedData = state.currentData;
          } else if (state is PrayerLocationLoading) {
            loadedData = state.currentData;
          } else if (state is PrayerError && state.lastSuccessfulState != null) {
            loadedData = state.lastSuccessfulState;
          }

          if (loadedData == null) {
            return const SizedBox.shrink();
          }

          final data = loadedData;
          final nextPrayer = data.nextPrayer ?? data.prayers.first;
          final prayers = data.prayers;

          // نستخدم CustomScrollView مع قائمة Sliver كسولة لبناء العناصر عند
          // الحاجة فقط، وكل بطاقة داخل RepaintBoundary حتى يبقى التمرير خفيفاً.
          return CustomScrollView(
            physics: const ClampTopScrollPhysics(
              parent: SmoothBouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
            ),
            slivers: [
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    switch (index) {
                      case 0:
                        // 1. الهيدر الفني العلوي مع الترحيب واسم صُحبة وزر الإشعارات
                        return const RepaintBoundary(child: HomeHeaderWidget());
                      case 1:
                        return SizedBox(height: 12.h);
                      case 2:
                        // 2. بطاقة متابعة قراءة القرآن الكريم
                        return const RepaintBoundary(
                          child: HomeQuranReadingCard(),
                        );
                      case 3:
                        return SizedBox(height: 14.h);
                      case 4:
                        // 3. بطاقة الزاد السريع والأذكار التفاعلية الذكية
                        return const RepaintBoundary(
                          child: HomeQuickDhikrCard(),
                        );
                      case 5:
                        return SizedBox(height: 14.h);
                      case 6:
                        // 4. بطاقة الصلاة القادمة والعداد التنازلي مع شريط المواقيت
                        return RepaintBoundary(
                          child: HomePrayerCard(
                            nextPrayer: nextPrayer,
                            timeRemaining:
                                PrayerTimesModel.formatTimeRemaining(
                                  nextPrayer.time,
                                  timeZone: nextPrayer.timeZone,
                                ),
                            prayers: prayers,
                            liveCountdown: true,
                          ),
                        );
                      case 7:
                        return SizedBox(height: 14.h);
                      case 8:
                        // 5. شبكة الخدمات السريعة
                        return const RepaintBoundary(
                          child: HomeQuickActionsGrid(),
                        );
                      default:
                        return SizedBox(height: 24.h);
                    }
                  },
                  addRepaintBoundaries: false,
                  childCount: 10,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildErrorWidget(BuildContext context, String message) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24.w),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.wifi_off_rounded, size: 80.sp, color: Colors.grey[400]),
            SizedBox(height: 24.h),
            Text(
              'لا يوجد اتصال بالإنترنت',
              style: AppTextStyles.headline.copyWith(color: Colors.grey[700]),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 12.h),
            Text(
              'يرجى التحقق من اتصالك بالإنترنت والمحاولة مرة أخرى',
              style: AppTextStyles.secondary.copyWith(color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 32.h),
            ElevatedButton.icon(
              onPressed: () {
                context.read<PrayerCubit>().loadPrayerTimes();
              },
              icon: const Icon(Icons.refresh),
              label: const Text('حاول مرة أخرى'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF143427),
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 12.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12.r),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
