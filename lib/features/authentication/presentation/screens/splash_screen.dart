import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../../../shared/widgets/brand_logo.dart';
import 'login_screen.dart';
import 'signed_in_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final user = await AuthRepositoryImpl().getSavedUser();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) =>
            user == null ? const LoginScreen() : signedInScreen(user),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: AppColors.textPrimary,
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandLogo(iconSize: 38, showText: false),
          SizedBox(height: 12),
          Text(
            'RaceDay',
            style: TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: 20),
          SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(
              color: Color(0xFFFFAB85),
              strokeWidth: 2,
            ),
          ),
        ],
      ),
    ),
  );
}
