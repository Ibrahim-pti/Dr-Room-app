import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/localization_extensions.dart';
import 'nurse_details_screen.dart';

class NurseListScreen extends StatefulWidget {
  final String? title;

  const NurseListScreen({super.key, this.title});

  @override
  State<NurseListScreen> createState() => _NurseListScreenState();
}

class _NurseListScreenState extends State<NurseListScreen> {
  List<Map<String, dynamic>> _allNurses = [];
  List<Map<String, dynamic>> _filteredNurses = [];
  bool _isLoading = true;
  
  final TextEditingController _searchCtrl = TextEditingController();
  
  // Quick filters (Horizontal tabs)
  String _selectedFilter = 'All';
  final List<String> _filters = [
    'All',
    'wound_emergency',
    'injection_cannula',
    'elderly_care',
    'pediatric_care',
  ];

  // Advanced filters (from Bottom Sheet)
  String _selectedCity = 'All';
  String _selectedServiceType = 'All';
  
  List<String> _dynamicCities = ['All'];
  final List<Map<String, dynamic>> _dynamicServiceTypes = [
    {'id': 'all', 'name': 'All', 'name_en': 'All', 'name_ar': 'الكل'},
    {'id': 'home_nursing', 'name': 'پەرستاری ماڵ', 'name_en': 'Home Nursing', 'name_ar': 'تمريض منزلي'},
    {'id': 'clinic', 'name': 'کلینیک', 'name_en': 'Clinic', 'name_ar': 'عيادة'},
    {'id': 'hospital', 'name': 'نەخۆشخانە', 'name_en': 'Hospital', 'name_ar': 'مستشفى'},
  ];

  @override
  void initState() {
    super.initState();
    _fetchNurses();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _tr(String key, BuildContext context) {
    final lang = context.locale.languageCode.toLowerCase();
    final isBadini = lang == 'kmr';
    final isKurdish = lang == 'ckb' || lang == 'ku' || isBadini;
    final isArabic = lang == 'ar';

    switch (key) {
      case 'all_nurses':
        if (isBadini) return 'هەمی پەرستار';
        if (isKurdish) return 'هەموو پەرستارەکان';
        if (isArabic) return 'جميع الممرضين';
        return 'All Nurses';
      case 'All':
        if (isBadini) return 'هەمی';
        if (isKurdish) return 'هەمووی';
        if (isArabic) return 'الكل';
        return 'All';
      case 'wound_emergency':
        if (isBadini) return 'فریاکەفتن و برینپێچی';
        if (isKurdish) return 'فریاکەوتن و برینپێچی';
        if (isArabic) return 'طوارئ وتضميد جروح';
        return 'Emergency & Wound';
      case 'injection_cannula':
        if (isBadini) return 'دەرزی و کانیۆلا';
        if (isKurdish) return 'دەرزی و کانیۆلا';
        if (isArabic) return 'حقن وكانيولا';
        return 'Injections & IV';
      case 'elderly_care':
        if (isBadini) return 'چاڤدێریا بەساڵاچوویان';
        if (isKurdish) return 'چاودێری بەساڵاچووان';
        if (isArabic) return 'رعاية كبار السن';
        return 'Elderly Care';
      case 'pediatric_care':
        if (isBadini) return 'چاڤدێریا زارۆکان';
        if (isKurdish) return 'چاودێری منداڵان';
        if (isArabic) return 'تمريض الأطفال';
        return 'Pediatric Care';
      case 'icu_care':
        if (isBadini) return 'چاڤدێریا چڕ';
        if (isKurdish) return 'چاودێری چڕ';
        if (isArabic) return 'العناية المركزة';
        return 'ICU Care';
      case 'search':
        if (isBadini) return 'گەڕیان بۆ ناڤێ پەرستاری...';
        if (isKurdish) return 'گەڕان بۆ ناوی پەرستار...';
        if (isArabic) return 'البحث عن ممرض...';
        return 'Search nurses...';
      case 'no_nurses':
        if (isBadini) return 'چ پەرستارەک نەهاتە دیتن';
        if (isKurdish) return 'هیچ پەرستارێک نەدۆزرایەوە';
        if (isArabic) return 'لم يتم العثور على ممرضين';
        return 'No nurses found';
      case 'request_service':
        if (isBadini) return 'داخوازکرن';
        if (isKurdish) return 'داواکردن';
        if (isArabic) return 'طلب خدمة';
        return 'Request';
      case 'available':
        if (isBadini) return 'ئامادەیە';
        if (isKurdish) return 'ئامادەیە';
        if (isArabic) return 'متاح';
        return 'Available';
      case 'unavailable':
        if (isBadini) return 'ئامادە نینە';
        if (isKurdish) return 'ئامادە نییە';
        if (isArabic) return 'غير متاح';
        return 'Unavailable';
      case 'top_experience':
        if (isBadini) return 'خودان ئەزموونترین';
        if (isKurdish) return 'بە ئەزموونترین';
        if (isArabic) return 'الأكثر خبرة';
        return 'Top Experienced';
      case 'nearest':
        if (isBadini) return 'نێزیکترین';
        if (isKurdish) return 'نزیکترین';
        if (isArabic) return 'الأقرب';
        return 'Nearest';
      case 'available_now':
        if (isBadini) return 'نوکە ئامادەیە';
        if (isKurdish) return 'ئامادەیە ئێستا';
        if (isArabic) return 'متاح الآن';
        return 'Available Now';
      case 'filter_nurses':
        if (isBadini) return 'پاژکرنا پەرستاران';
        if (isKurdish) return 'فلتەرکردنی پەرستارەکان';
        if (isArabic) return 'تصفية الممرضين';
        return 'Filter Nurses';
      case 'reset_filter':
        if (isBadini) return 'لابرن';
        if (isKurdish) return 'سڕینەوە';
        if (isArabic) return 'إعادة ضبط';
        return 'Reset';
      case 'filter_by_city':
        if (isBadini) return 'ل دووڤ باژێری';
        if (isKurdish) return 'بەپێی شار';
        if (isArabic) return 'حسب المدينة';
        return 'By City';
      case 'filter_by_service_type':
        if (isBadini) return 'ل دووڤ جۆرێ خزمەتێ';
        if (isKurdish) return 'بەپێی جۆری خزمەتگوزاری';
        if (isArabic) return 'حسب نوع الخدمة';
        return 'By Service Type';
      case 'city_all':
        if (isBadini) return 'هەمی باژێر';
        if (isKurdish) return 'هەموو شارەکان';
        if (isArabic) return 'جميع المدن';
        return 'All Cities';
      case 'city_erbil':
        if (isKurdish) return 'هەولێر';
        if (isArabic) return 'أربيل';
        return 'Erbil';
      case 'city_sulaymaniyah':
        if (isKurdish) return 'سلێمانی';
        if (isArabic) return 'السليمانية';
        return 'Sulaymaniyah';
      case 'city_duhok':
        if (isKurdish) return 'دهۆک';
        if (isArabic) return 'دهوك';
        return 'Duhok';
      case 'city_kirkuk':
        if (isKurdish) return 'کەرکووک';
        if (isArabic) return 'كركوك';
        return 'Kirkuk';
      case 'city_halabja':
        if (isKurdish) return 'هەڵەبجە';
        if (isArabic) return 'حلبجة';
        return 'Halabja';
      default:
        return key.tr();
    }
  }

  String _getLocalizedCityName(String city, BuildContext ctx) {
    final lower = city.toLowerCase().trim();
    if (lower == 'all') return _tr('city_all', ctx);
    if (lower.contains('erbil') || lower.contains('هەولێر') || lower.contains('أربيل')) return _tr('city_erbil', ctx);
    if (lower.contains('sulaymaniyah') || lower.contains('سلێمانی') || lower.contains('السليمانية')) return _tr('city_sulaymaniyah', ctx);
    if (lower.contains('duhok') || lower.contains('دهۆک') || lower.contains('دهوك')) return _tr('city_duhok', ctx);
    if (lower.contains('kirkuk') || lower.contains('کەرکووک') || lower.contains('كركوك')) return _tr('city_kirkuk', ctx);
    if (lower.contains('halabja') || lower.contains('هەڵەبجە') || lower.contains('حلبجة')) return _tr('city_halabja', ctx);
    return city;
  }

  String _getLocalizedServiceTypeName(Map<String, dynamic> type, BuildContext ctx) {
    if (type['id'] == 'all') return _tr('All', ctx);
    final lang = ctx.locale.languageCode.toLowerCase();
    final isKurdish = lang == 'ckb' || lang == 'ku' || lang == 'kmr';
    final isArabic = lang == 'ar';
    if (isArabic) return type['name_ar'] ?? type['name'] ?? '';
    if (!isKurdish) return type['name_en'] ?? type['name'] ?? '';
    return type['name'] ?? '';
  }

  TextStyle _kStyle({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.normal,
    Color color = const Color(0xFF0F172A),
    double? height,
  }) {
    return TextStyle(
      fontFamily: 'Rabar',
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
    );
  }

  Future<void> _fetchNurses() async {
    setState(() => _isLoading = true);
    try {
      final response = await ApiClient.get('/nurses');
      if (response.statusCode == 200 && mounted) {
        final decoded = jsonDecode(response.body);
        final List<dynamic> nurses = decoded['nurses'] ?? [];
        
        // Extract cities dynamically from the nurses list if not provided by API
        final extractedCities = nurses
            .map((n) => n['city']?.toString())
            .where((c) => c != null && c.isNotEmpty)
            .toSet()
            .cast<String>()
            .toList();
        if (!extractedCities.contains('All')) {
          extractedCities.insert(0, 'All');
        }

        setState(() {
          _allNurses = nurses.cast<Map<String, dynamic>>();
          _dynamicCities = extractedCities;
          _isLoading = false;
        });
        _filterNurses();
      }
    } catch (e) {
      debugPrint('Error fetching nurses: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _filterNurses() {
    final query = _searchCtrl.text.toLowerCase().trim();
    setState(() {
      var list = _allNurses.where((n) {
        final name = [
          n['name'],
          n['name_ku'],
          n['name_kmr'],
          n['name_ar'],
          n['name_en'],
        ].map((v) => (v ?? '').toString().toLowerCase()).join(' ');
        final specialty = (n['specialty'] ?? '').toString().toLowerCase();
        final specialtyEn = (n['specialty_en'] ?? '').toString().toLowerCase();
        final specialtyAr = (n['specialty_ar'] ?? '').toString().toLowerCase();
        final specialtyKu = (n['specialty_ku'] ?? '').toString().toLowerCase();
        final city = (n['city'] ?? '').toString().toLowerCase();
        final serviceType = (n['service_type'] ?? '').toString().toLowerCase();

        // Search text
        final matchesQuery = query.isEmpty ||
            name.contains(query) ||
            specialty.contains(query) ||
            specialtyKu.contains(query) ||
            specialtyAr.contains(query) ||
            specialtyEn.contains(query);

        // Quick horizontal tab
        bool matchesTopTab = true;
        if (_selectedFilter == 'wound_emergency') {
          matchesTopTab = specialty.contains('فریاکەوتن') ||
              specialty.contains('برین') ||
              specialtyEn.contains('wound') ||
              specialtyEn.contains('emergency');
        } else if (_selectedFilter == 'injection_cannula') {
          matchesTopTab = specialty.contains('دەرزی') ||
              specialty.contains('کانیۆلا') ||
              specialtyEn.contains('injection') ||
              specialtyEn.contains('cannula');
        } else if (_selectedFilter == 'elderly_care') {
          matchesTopTab = specialty.contains('بەساڵاچوو') ||
              specialtyEn.contains('elderly');
        } else if (_selectedFilter == 'pediatric_care') {
          matchesTopTab = specialty.contains('منداڵ') ||
              specialtyEn.contains('pediatric');
        }

        // City filter from advanced modal
        bool matchesCity = true;
        if (_selectedCity != 'All' && _selectedCity.isNotEmpty) {
          matchesCity = city == _selectedCity.toLowerCase();
        }

        // Service Type filter from advanced modal
        bool matchesServiceType = true;
        if (_selectedServiceType != 'All' && _selectedServiceType != 'all' && _selectedServiceType.isNotEmpty) {
          matchesServiceType = serviceType == _selectedServiceType.toLowerCase();
        }

        return matchesQuery && matchesTopTab && matchesCity && matchesServiceType;
      }).toList();

      _filteredNurses = list;
    });
  }

  void _showAdvancedFilterModal() {
    String tempCity = _selectedCity;
    String tempServiceType = _selectedServiceType;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 30),
              decoration: BoxDecoration(
                color: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : Colors.white),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(32),
                  topRight: Radius.circular(32),
                ),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Drag Handle
                    Center(
                      child: Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Header: Title & Reset Button
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _tr('filter_nurses', context),
                          style: _kStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF0F172A)),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            setModalState(() {
                              tempCity = 'All';
                              tempServiceType = 'all';
                            });
                          },
                          child: Text(
                            _tr('reset_filter', context),
                            style: _kStyle(
                              color: const Color(0xFFEF4444),
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),

                    // ── Section 1: By City ──
                    Row(
                      children: [
                        const Icon(
                          Iconsax.location,
                          color: Color(0xFF0D9488),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _tr('filter_by_city', context),
                          style: _kStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1E293B),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _dynamicCities.map((city) {
                        final isSel = tempCity.toLowerCase() == city.toLowerCase();
                        return GestureDetector(
                          onTap: () {
                            setModalState(() => tempCity = city);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isSel
                                  ? const Color(0xFF0D9488)
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSel
                                    ? const Color(0xFF0D9488)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Text(
                              _getLocalizedCityName(city, context),
                              style: _kStyle(
                                color: isSel
                                    ? Colors.white
                                    : const Color(0xFF334155),
                                fontWeight: isSel
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 24),

                    // ── Section 2: By Service Type ──
                    Row(
                      children: [
                        const Icon(
                          Iconsax.category,
                          color: Color(0xFF0D9488),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _tr('filter_by_service_type', context),
                          style: _kStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1E293B),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _dynamicServiceTypes.map((type) {
                        final typeId = type['id'] as String;
                        final isSel = tempServiceType == typeId;
                        return GestureDetector(
                          onTap: () {
                            setModalState(() => tempServiceType = typeId);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isSel
                                  ? const Color(0xFF0D9488)
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSel
                                    ? const Color(0xFF0D9488)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Text(
                              _getLocalizedServiceTypeName(type, context),
                              style: _kStyle(
                                color: isSel
                                    ? Colors.white
                                    : const Color(0xFF334155),
                                fontWeight: isSel
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 26),

                    // ── Apply Button ──
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          setState(() {
                            _selectedCity = tempCity;
                            _selectedServiceType = tempServiceType;
                          });
                          _filterNurses();
                          Navigator.pop(context);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0D9488),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          _tr('apply_filter', context),
                          style: _kStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      body: RefreshIndicator(
        color: const Color(0xFF0D9488),
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        displacement: 40,
        onRefresh: _fetchNurses,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          slivers: [
            _buildSliverAppBar(),
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSearchAndFilters(),
                  if (_isLoading)
                    const SizedBox(
                      height: 300,
                      child: Center(child: CircularProgressIndicator(color: Color(0xFF0D9488))),
                    )
                  else if (_filteredNurses.isEmpty)
                    SizedBox(
                      height: 300,
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.05),
                                    blurRadius: 20,
                                    offset: const Offset(0, 10),
                                  ),
                                ],
                              ),
                              child: Icon(Iconsax.search_normal_1, size: 48, color: Color(0xFF94A3B8)),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              _tr('no_nurses', context),
                              style: _kStyle(color: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFFCBD5E1) : const Color(0xFF475569)), fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ).animate().fadeIn(duration: 500.ms).slideY(begin: 0.1),
                      ),
                    )
                  else
                    ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _filteredNurses.length,
                      itemBuilder: (context, index) {
                        return _buildPremiumNurseCard(_filteredNurses[index], index);
                      },
                    ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSliverAppBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SliverAppBar(
      pinned: true,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      leadingWidth: 64,
      leading: Padding(
        padding: const EdgeInsetsDirectional.only(start: 16),
        child: Center(
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
              ),
              child: Icon(
                Icons.arrow_back_ios_new,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                size: 16,
              ),
            ),
          ),
        ),
      ),
      title: Text(
        widget.title ?? _tr('all_nurses', context),
        style: _kStyle(color: isDark ? Colors.white : const Color(0xFF0F172A), fontSize: 17, fontWeight: FontWeight.bold),
      ),
      actions: const [SizedBox(width: 64)],
    );
  }

  Widget _buildSearchAndFilters() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      color: isDark ? const Color(0xFF0F172A) : Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Search Bar ──
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 54,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 16),
                      const Icon(Iconsax.search_normal_1, color: Color(0xFF94A3B8), size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => _filterNurses(),
                          style: _kStyle(color: isDark ? Colors.white : const Color(0xFF0F172A), fontSize: 14),
                          decoration: InputDecoration(
                            hintText: _tr('search', context),
                            hintStyle: _kStyle(color: const Color(0xFF94A3B8), fontSize: 13),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onTap: _showAdvancedFilterModal,
                child: Container(
                  height: 54,
                  width: 54,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D9488),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0D9488).withValues(alpha: 0.28),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Iconsax.setting_4, color: Colors.white),
                ),
              ),
            ],
          ).animate().fadeIn(delay: 100.ms).slideY(begin: 0.1),

          const SizedBox(height: 18),

          // ── Quick Filter Tabs (Horizontal) ──
          SizedBox(
            height: 42,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _filters.length,
              itemBuilder: (context, index) {
                final filter = _filters[index];
                final isSelected = _selectedFilter == filter;
                return GestureDetector(
                  onTap: () {
                    setState(() => _selectedFilter = filter);
                    _filterNurses();
                  },
                  child: Container(
                    margin: const EdgeInsetsDirectional.only(end: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF0D9488)
                          : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC)),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFF0D9488)
                            : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                        width: 1.2,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: const Color(0xFF0D9488).withValues(alpha: 0.25),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      _tr(filter, context),
                      style: _kStyle(
                        color: isSelected
                            ? Colors.white
                            : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569)),
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        fontSize: 13,
                      ),
                    ),
                  ),
                );
              },
            ),
          ).animate().fadeIn(delay: 200.ms).slideX(begin: 0.1),
        ],
      ),
    );
  }

  Widget _buildPremiumNurseCard(Map<String, dynamic> nurse, int index) {
    final userObj = nurse['user'] is Map ? nurse['user'] as Map : nurse;
    final name = context.localizedField(userObj, 'name', fallback: 'nurse'.tr());
    final specialty = context.localizedField(nurse, 'specialty', fallback: '');

    final fallbackImages = [
      'https://images.unsplash.com/photo-1594824813511-236b283d0cfa?w=400&h=300&fit=crop&crop=face,top&q=80',
      'https://images.unsplash.com/photo-1559839734-2b71ea197ec2?w=400&h=300&fit=crop&crop=face,top&q=80',
      'https://images.unsplash.com/photo-1622253692010-333f2da6031d?w=400&h=300&fit=crop&crop=face,top&q=80',
      'https://images.unsplash.com/photo-1582750433449-648ed127bb54?w=400&h=300&fit=crop&crop=face,top&q=80',
      'https://images.unsplash.com/photo-1579684385127-1ef15d508118?w=400&h=300&fit=crop&crop=face,top&q=80',
      'https://images.unsplash.com/photo-1537368910025-700350fe46c7?w=400&h=300&fit=crop&crop=face,top&q=80',
      'https://images.unsplash.com/photo-1651008376811-b90baee60c1f?w=400&h=300&fit=crop&crop=face,top&q=80',
    ];

    final rawImage = nurse['image']?.toString() ?? nurse['image_path']?.toString();
    final isCustomUpload = rawImage != null &&
        rawImage.isNotEmpty &&
        !rawImage.contains('default') &&
        !rawImage.contains('assets/images/default');
    final image = isCustomUpload
        ? (rawImage.startsWith('http') || rawImage.startsWith('assets/')
            ? rawImage
            : ApiClient.getImageUrl(rawImage))
        : fallbackImages[index % fallbackImages.length];
    final isNetworkImg = image.startsWith('http');
    final isAvailable = nurse['is_available'] == true;
    final rating = double.tryParse(nurse['rating']?.toString() ?? '') ?? 0.0;
    final city = nurse['city'] ?? '';

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => NurseDetailsScreen(
              nurse: nurse,
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : Colors.white),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: const Color(0xFFE2E8F0).withValues(alpha: 0.8),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // ── Image ──
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(
                width: 96,
                height: 96,
                child: isNetworkImg
                    ? CachedNetworkImage(
                        imageUrl: image,
                        width: 96,
                        height: 96,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, -0.35),
                        errorWidget: (context, url, error) =>
                            _buildNursePlaceholder(name),
                      )
                    : Image.asset(
                        image,
                        width: 96,
                        height: 96,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, -0.35),
                        errorBuilder: (context, error, stackTrace) =>
                            _buildNursePlaceholder(name),
                      ),
              ),
            ),
            const SizedBox(width: 14),

            // ── Right: Details ──
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Nurse Name & Specialty
                  Text(
                    name.isNotEmpty ? name : 'nurse'.tr(),
                    style: _kStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF0F172A)),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (specialty.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      specialty,
                      style: _kStyle(
                        fontSize: 12,
                        color: const Color(0xFF0D9488),
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 6),

                  // 2. Middle Row: Location Pin + City + Rating Badge beside it
                  Row(
                    children: [
                      Icon(
                        Iconsax.location,
                        color: Color(0xFF0D9488),
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          _getLocalizedCityName(
                              '${city.isNotEmpty ? city : 'Erbil'}', context),
                          style: _kStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                            fontSize: 12,
                            fontWeight: FontWeight.normal,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 10),

                      // Rating Pill beside location
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              color: Color(0xFFD97706),
                              size: 13,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              rating > 0 ? rating.toStringAsFixed(1) : '4.8',
                              style: _kStyle(
                                color: const Color(0xFFB45309),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // 3. Bottom Row: [ Availability Status ] & [ "زیاتر ببینە" Button ]
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Open / Closed Status Pill in the Bottom Row
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: isAvailable
                              ? const Color(0xFFECFDF5)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isAvailable
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF94A3B8),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isAvailable
                                  ? _tr('available_now', context)
                                  : _tr('unavailable', context),
                              style: _kStyle(
                                color: isAvailable
                                    ? const Color(0xFF047857)
                                    : const Color(0xFF64748B),
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // "زیاتر ببینە" Button
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDFA),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _tr('view_more', context),
                              style: _kStyle(
                                color: const Color(0xFF0D9488),
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.arrow_forward_ios,
                              color: Color(0xFF0D9488),
                              size: 9,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ).animate().fadeIn(delay: (60 * index).ms).slideY(begin: 0.08, end: 0);
  }

  Widget _buildNursePlaceholder(String name) {
    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDFA),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Iconsax.health, color: Color(0xFF0D9488), size: 32),
            if (name.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                name.split(' ').first,
                style: _kStyle(
                  color: const Color(0xFF0D9488),
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}