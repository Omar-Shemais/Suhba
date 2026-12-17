import 'package:flutter/material.dart';
import 'package:islamic_app/core/initialization/app_initializer.dart';
import '../widgets/main_home_view_body.dart';

class MainHomeScreen extends StatefulWidget {
  const MainHomeScreen({super.key});

  @override
  State<MainHomeScreen> createState() => _MainHomeScreenState();
}

class _MainHomeScreenState extends State<MainHomeScreen> {
  @override
  void initState() {
    super.initState();
    // نبدأ الخدمات الخلفية الثقيلة بعد رسم الرئيسية والاستقرار حتى لا
    // تتنافس مع أول إطار أو أول تمرير للمستخدم.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AppInitializer.startBackgroundServices();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        top: false,
        child: MainHomeViewBody(),
      ),
    );
  }
}
