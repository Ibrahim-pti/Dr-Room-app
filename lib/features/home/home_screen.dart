import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:shimmer/shimmer.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/providers/appointment_provider.dart';
import '../../core/services/app_version_service.dart';
import '../../core/services/feedback_survey_service.dart';
import 'promo_carousel.dart';
import 'widgets/home_header.dart';
import 'widgets/emergency_sos_banner.dart';
import 'widgets/services_category_grid.dart';
import 'widgets/top_nurses_section.dart';
import 'widgets/top_labs_section.dart';
import '../settings/personal_information_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  bool _isLoading = false;
  String _userName = '';
  String? _profileImageUrl;
  List<dynamic> _banners = [];
  List<dynamic> _topNurses = [];
  List<dynamic> _topLabs = [];

  @override
  void initState() {
    super.initState();
    _loadCachedUser();
    _fetchHomeData();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      AppVersionService.checkAppVersion(context);
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');
      if (token != null && token.isNotEmpty && mounted) {
        context.read<AppointmentProvider>().fetchAppointments();
        FeedbackSurveyService.checkAndShow(context);
      }
    });
  }

  Future<void> _loadCachedUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');
      final isGuest = token == null || token.isEmpty;
      final un = isGuest ? '' : (prefs.getString('user_name') ?? '');
      final profileImg = isGuest
          ? null
          : (prefs.getString('user_profile_image') ??
              prefs.getString('profile_image'));
      if (mounted) {
        setState(() {
          _userName = un.isNotEmpty ? un : 'guest_user'.tr();
          _profileImageUrl = profileImg;
        });
      }
    } catch (_) {}
  }

  void refresh() {
    _loadCachedUser();
    _fetchHomeData();
  }

  Future<void> _fetchHomeData() async {
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');
      final isGuest = token == null || token.isEmpty;
      final un = isGuest ? '' : (prefs.getString('user_name') ?? '');
      final userName = un.isNotEmpty ? un : 'guest_user'.tr();
      final profileImg = isGuest
          ? null
          : (prefs.getString('user_profile_image') ?? prefs.getString('profile_image'));

      final response = await ApiClient.get('/home');
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (mounted) {
          setState(() {
            _banners = data['banners'] ?? [];
            _topNurses = data['top_nurses'] ?? [];
            _topLabs = data['top_labs'] ?? [];
            _userName = userName;
            _profileImageUrl = profileImg;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _userName = userName;
            _profileImageUrl = profileImg;
          });
        }
      }

      if (_topLabs.isEmpty) {
        try {
          final lRes = await ApiClient.get('/labs');
          if (lRes.statusCode == 200) {
            final lData = jsonDecode(lRes.body);
            final list = (lData is Map && lData['data'] is List)
                ? lData['data']
                : (lData is List ? lData : []);
            if (mounted && list is List) {
              setState(() => _topLabs = list);
            }
          }
        } catch (_) {}
      }

      if (_banners.isEmpty) {
        try {
          final bRes = await ApiClient.get('/banners');
          if (bRes.statusCode == 200) {
            final bData = jsonDecode(bRes.body);
            if (bData is List && mounted) {
              setState(() {
                _banners = bData;
              });
            }
          }
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Error fetching home data: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      body: Column(
        children: [
          // ── Fixed Top Curved Header & Search (Never moves) ──
          HomeHeader(
            userName: _userName,
            profileImageUrl: _profileImageUrl,
            onAvatarTap: () async {
              final res = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const PersonalInformationScreen(),
                ),
              );
              if (res == true || mounted) {
                _loadCachedUser();
              }
            },
          ),

          // ── Scrollable & Refreshable Body ──
          Expanded(
            child: RefreshIndicator(
              onRefresh: _fetchHomeData,
              color: const Color(0xFF3B82F6),
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF1E293B)
                  : Colors.white,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),

                        // ── Banners / Promo Carousel ──
                        if (_isLoading)
                          _buildBannerSkeleton(context)
                        else if (_banners.isNotEmpty) ...[
                          PromoCarousel(banners: _banners)
                              .animate()
                              .fadeIn(duration: 400.ms)
                              .slideY(begin: 0.1, end: 0, curve: Curves.easeOut),
                          const SizedBox(height: 8),
                        ],

                        // ── Emergency SOS Banner ──
                        const EmergencySosBanner(),
                        const SizedBox(height: 6),

                        // ── Services Categories Grid ──
                        const SizedBox(height: 2),
                        const ServicesCategoryGrid(),

                        // ── Top Laboratories Section ──
                        if (_topLabs.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          TopLabsSection(topLabs: _topLabs),
                        ],

                        // ── Top Nurses Section ──
                        if (_topNurses.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          TopNursesSection(topNurses: _topNurses),
                        ],

                        // ── Bottom Padding for Floating MainShell Bar ──
                        SizedBox(
                          height: AppInsets.floatingBottomOffset(
                                context,
                                fallback: 16,
                                extraAboveBar: 8,
                              ) +
                              86,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBannerSkeleton(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Shimmer.fromColors(
      baseColor: isDark ? Colors.grey[800]! : Colors.grey[300]!,
      highlightColor: isDark ? Colors.grey[700]! : Colors.grey[100]!,
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            height: 155,
            decoration: BoxDecoration(
              color: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : Colors.white),
              borderRadius: BorderRadius.circular(24),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              3,
              (index) => Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: index == 0 ? 20 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : Colors.white),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}