import 'package:flutter/material.dart';

import '../../../../core/network/supabase_client.dart';
import '../../community_injector.dart' as community_di;

/// يمنع فتح صفحة المجتمع قبل جهوزية Supabase، ويعرض شاشة انتظار/إعادة محاولة
/// بدلاً من الانهيار عندما يكون التطبيق بدون إنترنت.
class CommunityGate extends StatefulWidget {
  final Widget Function(BuildContext context) builder;

  const CommunityGate({super.key, required this.builder});

  @override
  State<CommunityGate> createState() => _CommunityGateState();
}

class _CommunityGateState extends State<CommunityGate> {
  bool _loading = false;
  String? _error;

  Future<void> _retry() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await SupabaseClientWrapper.init().timeout(const Duration(seconds: 8));
      community_di.setupCommunityInjector();
    } catch (_) {
      _error = 'تعذر الاتصال بخدمة المجتمع. تأكد من اتصالك بالإنترنت وحاول مرة أخرى.';
    }
    if (mounted) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (SupabaseClientWrapper.isInitialized) {
      try {
        return widget.builder(context);
      } catch (_) {
        // قد تكون الخدمات لم تُسجّل بعد؛ نكمل لشاشة إعادة المحاولة.
      }
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF1E2125) : const Color(0xFFFAF5ED),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: isDark ? Colors.white : const Color(0xFF38291D),
          ),
          onPressed: () => Navigator.maybePop(context),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_loading)
                const CircularProgressIndicator()
              else ...[
                Icon(
                  Icons.wifi_off_rounded,
                  size: 56,
                  color: isDark ? Colors.white54 : const Color(0xFF8C7A6B),
                ),
                const SizedBox(height: 16),
                Text(
                  _error ?? 'جاري تجهيز خدمة المجتمع...',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    color: isDark ? Colors.white : const Color(0xFF38291D),
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _retry,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF143427),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
