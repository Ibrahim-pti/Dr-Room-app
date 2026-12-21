import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:http/http.dart' as http;
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/currency.dart';
import '../../core/utils/date_format_utils.dart';
import '../../core/utils/localization_extensions.dart';
import '../../core/utils/translation_helper.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import 'admin_ui.dart';
import 'services/admin_report_pdf_service.dart';
import 'widgets/admin_pdf_actions.dart';

class AdminBannersScreen extends StatefulWidget {
  final List<dynamic>? initialBannersOverride;

  const AdminBannersScreen({
    super.key,
    this.initialBannersOverride,
  });

  @override
  State<AdminBannersScreen> createState() => _AdminBannersScreenState();
}

class _AdminBannersScreenState extends State<AdminBannersScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<dynamic> _banners = [];
  bool _isLoading = true;

  DateTime? _selectedDate;
  DateTimeRange? _selectedDateRange;
  int? _selectedWeekday;

  static const List<int> _kurdishWeekOrder = [
    DateTime.saturday,
    DateTime.sunday,
    DateTime.monday,
    DateTime.tuesday,
    DateTime.wednesday,
    DateTime.thursday,
    DateTime.friday,
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    if (widget.initialBannersOverride != null) {
      _banners = List<dynamic>.from(widget.initialBannersOverride!);
      _isLoading = false;
    } else {
      _fetchBanners();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchBanners() async {
    if (widget.initialBannersOverride != null) return;
    setState(() => _isLoading = true);
    try {
      final response = await ApiClient.get('/admin/banners');
      if (mounted) {
        setState(() {
          if (response.statusCode == 200) {
            final decoded = jsonDecode(response.body);
            _banners = decoded is List
                ? decoded
                : (decoded is Map && decoded['data'] is List
                    ? decoded['data'] as List
                    : []);
          }
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime? _bannerEffectiveDate(dynamic banner) {
    return DateFormatUtils.parseFlexibleDate(
      banner['ad_date'] ?? banner['created_at'],
    );
  }

  bool _isBannerArchived(dynamic banner) {
    if (banner['is_effectively_archived'] == true ||
        banner['is_archived'] == true ||
        banner['is_archived'] == 1) {
      return true;
    }
    if (banner['is_active'] == false || banner['is_active'] == 0) {
      return true;
    }
    final endDt = DateFormatUtils.parseFlexibleDate(banner['end_date']);
    if (endDt != null && _dayOnly(endDt).isBefore(_dayOnly(DateTime.now()))) {
      return true;
    }
    return false;
  }

  bool get _hasActiveDateDayFilter =>
      _selectedDate != null ||
      _selectedDateRange != null ||
      _selectedWeekday != null;

  List<dynamic> _applyDateDayFilter(List<dynamic> source) {
    if (!_hasActiveDateDayFilter) return source;
    return source.where((b) {
      final dt = _bannerEffectiveDate(b);
      if (dt == null) return false;
      final d = _dayOnly(dt);
      if (_selectedDate != null && d != _dayOnly(_selectedDate!)) {
        return false;
      }
      if (_selectedDateRange != null) {
        final start = _dayOnly(_selectedDateRange!.start);
        final end = _dayOnly(_selectedDateRange!.end);
        if (d.isBefore(start) || d.isAfter(end)) return false;
      }
      if (_selectedWeekday != null && dt.weekday != _selectedWeekday) {
        return false;
      }
      return true;
    }).toList();
  }

  double _bannerPrice(dynamic b) =>
      double.tryParse('${b['price'] ?? 0}') ?? 0.0;

  Future<void> _pickFilterDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDate = picked;
      _selectedDateRange = null;
    });
  }

  Future<void> _pickFilterRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 2, 12, 31),
      initialDateRange: _selectedDateRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 7)),
            end: now,
          ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDateRange = picked;
      _selectedDate = null;
    });
  }

  void _toggleTodayFilter() {
    final today = _dayOnly(DateTime.now());
    setState(() {
      if (_selectedDate != null && _dayOnly(_selectedDate!) == today) {
        _selectedDate = null;
      } else {
        _selectedDate = today;
        _selectedDateRange = null;
      }
    });
  }

  void _clearDateDayFilters() {
    setState(() {
      _selectedDate = null;
      _selectedDateRange = null;
      _selectedWeekday = null;
    });
  }

  Future<void> _toggleArchiveBanner(dynamic banner, bool toArchive) async {
    final id = banner['id'];
    if (id == null) return;
    try {
      final path = toArchive
          ? '/admin/banners/$id/archive'
          : '/admin/banners/$id/restore';
      final response = await ApiClient.post(path);
      if (!mounted) return;
      if (response.statusCode == 200) {
        AdminUi.toast(
          context,
          toArchive
              ? 'admin_banners_archived_ok'.tr()
              : 'admin_banners_restored_ok'.tr(),
        );
        _fetchBanners();
      } else {
        AdminUi.toast(
          context,
          '${'error_occurred'.tr()} (${response.statusCode})',
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _deleteBanner(int id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'admin_banners_delete_title'.tr(),
          style: const TextStyle(
            fontFamily: 'Rabar',
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'admin_banners_delete_msg'.tr(),
          style: const TextStyle(fontFamily: 'Rabar', fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: Text(
              'cancel'.tr(),
              style: const TextStyle(fontFamily: 'Rabar'),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: Text(
              'delete'.tr(),
              style: const TextStyle(
                fontFamily: 'Rabar',
                color: Color(0xFFEF4444),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      final response = await ApiClient.delete('/admin/banners/$id');
      if (!mounted) return;
      if (response.statusCode == 200 || response.statusCode == 204) {
        _fetchBanners();
      } else {
        AdminUi.toast(
          context,
          'error_occurred'.tr(),
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _showBannerFormModal({Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    File? selectedImage;
    final titleController = TextEditingController(
      text: (existing?['title'] ?? '').toString(),
    );
    final advertiserController = TextEditingController(
      text: (existing?['advertiser_name'] ?? '').toString(),
    );
    final initialPrice = _bannerPrice(existing ?? const {});
    final priceController = TextEditingController(
      text: initialPrice > 0 ? initialPrice.round().toString() : '',
    );
    DateTime startDate =
        DateFormatUtils.parseFlexibleDate(existing?['ad_date']) ??
            DateTime.now();
    DateTime? endDate =
        DateFormatUtils.parseFlexibleDate(existing?['end_date']);
    String paymentMethod =
        (existing?['payment_method'] ?? 'cash').toString().trim();
    if (paymentMethod.isEmpty) paymentMethod = 'cash';
    bool isSubmitting = false;

    const paymentMethods = [
      ('cash', 'کاش'),
      ('fastpay', 'FastPay'),
      ('fib', 'FIB'),
      ('zaincash', 'ZainCash'),
      ('card', 'کارت'),
    ];

    String ymd(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    await showAppModalBottomSheet(
      context: context,
      builder: (ctx) {
        final lang = Localizations.maybeLocaleOf(ctx)?.languageCode ?? 'ckb';
        return StatefulBuilder(
          builder: (context, setModalState) {
            final startWeekday =
                DateFormatUtils.weekdayName(startDate.weekday, localeCode: lang);
            final startFormatted =
                DateFormatUtils.formatShortDate(startDate, localeCode: lang);

            return AppBottomSheetContainer(
              backgroundColor: AppColors.getSurface(ctx),
              horizontalPadding: 20,
              topPadding: 14,
              extraBottomPadding: 22,
              topRadius: 28,
              showDragHandle: true,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 6),
                    Text(
                      isEdit
                          ? 'admin_banners_edit_title'.tr()
                          : 'admin_banners_add_title'.tr(),
                      style: TextStyle(
                        color: AppColors.getTextTitle(context),
                        fontFamily: 'Rabar',
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Title
                    _modalInput(
                      context: context,
                      controller: titleController,
                      hint: 'admin_banners_title_hint'.tr(),
                      icon: Iconsax.text,
                    ),
                    const SizedBox(height: 10),

                    // Advertiser
                    _modalInput(
                      context: context,
                      controller: advertiserController,
                      hint: 'admin_banners_advertiser_hint'.tr(),
                      icon: Iconsax.building,
                    ),
                    const SizedBox(height: 10),

                    // Ad Revenue Price -> General Accounting
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color:
                              const Color(0xFF10B981).withValues(alpha: 0.28),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Iconsax.wallet_money,
                                size: 16,
                                color: Color(0xFF059669),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'admin_banners_price_label'.tr(),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF059669),
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF059669),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'admin_banners_general_account_badge'.tr(),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            decoration: BoxDecoration(
                              color: AppColors.getSurface(context),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.getBorder(context),
                              ),
                            ),
                            child: TextField(
                              controller: priceController,
                              keyboardType: TextInputType.number,
                              style: TextStyle(
                                color: AppColors.getTextTitle(context),
                                fontFamily: 'Rabar',
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                              decoration: InputDecoration(
                                hintText: 'admin_banners_price_hint'.tr(),
                                hintStyle: TextStyle(
                                  color: AppColors.getTextSubtitle(context),
                                  fontFamily: 'Rabar',
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.normal,
                                ),
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'admin_banners_accounting_note'.tr(),
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 11,
                              color: AppColors.getTextSubtitle(context),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: paymentMethods.map((m) {
                                final selected = paymentMethod == m.$1;
                                return Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 6,
                                  ),
                                  child: InkWell(
                                    onTap: () => setModalState(
                                      () => paymentMethod = m.$1,
                                    ),
                                    borderRadius: BorderRadius.circular(9),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? const Color(0xFF059669)
                                            : AppColors.getSurface(context),
                                        borderRadius: BorderRadius.circular(9),
                                        border: Border.all(
                                          color: selected
                                              ? const Color(0xFF059669)
                                              : AppColors.getBorder(context),
                                        ),
                                      ),
                                      child: Text(
                                        m.$2,
                                        style: TextStyle(
                                          fontFamily: 'Rabar',
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: selected
                                              ? Colors.white
                                              : AppColors.getTextSubtitle(
                                                  context,
                                                ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Start Date & Weekday + Optional End Date
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: startDate,
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2030),
                              );
                              if (picked != null) {
                                setModalState(() {
                                  startDate = picked;
                                  if (endDate != null &&
                                      endDate!.isBefore(startDate)) {
                                    endDate = startDate;
                                  }
                                });
                              }
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: AppColors.getBackground(context),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppColors.getBorder(context),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'admin_banners_start_date'.tr(),
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 10.5,
                                      color: AppColors.getTextSubtitle(context),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '$startWeekday · $startFormatted',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.getTextTitle(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: endDate ?? startDate,
                                firstDate: startDate,
                                lastDate: DateTime(2030),
                              );
                              if (picked != null) {
                                setModalState(() => endDate = picked);
                              }
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: AppColors.getBackground(context),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppColors.getBorder(context),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'admin_banners_end_date'.tr(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Rabar',
                                            fontSize: 10.5,
                                            color: AppColors.getTextSubtitle(
                                              context,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          endDate != null
                                              ? DateFormatUtils.formatShortDate(
                                                  endDate!,
                                                  localeCode: lang,
                                                )
                                              : '—',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Rabar',
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.getTextTitle(
                                              context,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (endDate != null)
                                    GestureDetector(
                                      onTap: () =>
                                          setModalState(() => endDate = null),
                                      child: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: Color(0xFFEF4444),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Image picker
                    GestureDetector(
                      onTap: () async {
                        final picker = ImagePicker();
                        final xfile = await picker.pickImage(
                          source: ImageSource.gallery,
                          imageQuality: 65,
                          maxWidth: 1200,
                        );
                        if (xfile != null) {
                          setModalState(() => selectedImage = File(xfile.path));
                        }
                      },
                      child: Container(
                        height: 145,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.getBackground(context),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: selectedImage != null
                                ? AppColors.primary
                                : AppColors.getBorder(context),
                            width: 1.5,
                          ),
                        ),
                        child: selectedImage != null
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(14.5),
                                child: Image.file(
                                  selectedImage!,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.1,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Iconsax.add_circle,
                                      size: 28,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'admin_banners_pick_image'.tr(),
                                    style: TextStyle(
                                      color: AppColors.getTextSubtitle(context),
                                      fontFamily: 'Rabar',
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                if (!isEdit && selectedImage == null) return;
                                final messenger = ScaffoldMessenger.of(this.context);
                                final nav = Navigator.of(ctx);
                                setModalState(() => isSubmitting = true);

                                try {
                                  final prefs =
                                      await SharedPreferences.getInstance();
                                  final token = prefs.getString('auth_token');
                                  final uri = isEdit
                                      ? Uri.parse(
                                          '${ApiClient.baseUrl}/admin/banners/${existing['id']}',
                                        )
                                      : Uri.parse(
                                          '${ApiClient.baseUrl}/admin/banners',
                                        );

                                  final request = http.MultipartRequest('POST', uri);
                                  if (isEdit) {
                                    request.fields['_method'] = 'PUT';
                                  }
                                  request.headers['Authorization'] =
                                      'Bearer $token';
                                  request.headers['Accept'] = 'application/json';
                                  request.headers['Accept-Language'] =
                                      ApiClient.activeLocale;

                                  final titleText = titleController.text.trim();
                                  request.fields['title'] = titleText;
                                  if (titleText.isNotEmpty) {
                                    final tr = await TranslationHelper.translate(
                                      titleText,
                                    );
                                    request.fields['title_en'] = tr['en'] ?? '';
                                    request.fields['title_ar'] = tr['ar'] ?? '';
                                    request.fields['title_kmr'] = tr['kmr'] ?? '';
                                  }
                                  request.fields['advertiser_name'] =
                                      advertiserController.text.trim();
                                  final parsedPrice = double.tryParse(
                                        DateFormatUtils.normalizeDigits(
                                          priceController.text.trim(),
                                        ),
                                      ) ??
                                      0.0;
                                  request.fields['price'] =
                                      parsedPrice.toString();
                                  request.fields['payment_method'] =
                                      paymentMethod;
                                  request.fields['ad_date'] = ymd(startDate);
                                  if (endDate != null) {
                                    request.fields['end_date'] = ymd(endDate!);
                                  }
                                  if (!isEdit) {
                                    request.fields['is_active'] = '1';
                                    request.fields['sort_order'] = '0';
                                  }

                                  if (selectedImage != null) {
                                    request.files.add(
                                      await http.MultipartFile.fromPath(
                                        'image',
                                        selectedImage!.path,
                                      ),
                                    );
                                  }

                                  final res = await request.send();
                                  if (ctx.mounted) {
                                    setModalState(() => isSubmitting = false);
                                  }

                                  if (res.statusCode == 201 ||
                                      res.statusCode == 200) {
                                    nav.pop();
                                    _fetchBanners();
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          isEdit
                                              ? 'admin_banners_updated_ok'.tr()
                                              : 'admin_banners_added_ok'.tr(),
                                          style: const TextStyle(
                                            fontFamily: 'Rabar',
                                          ),
                                        ),
                                        backgroundColor: const Color(0xFF10B981),
                                      ),
                                    );
                                  } else {
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '${'error_occurred'.tr()} (${res.statusCode})',
                                          style: const TextStyle(
                                            fontFamily: 'Rabar',
                                          ),
                                        ),
                                        backgroundColor: const Color(0xFFEF4444),
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  if (ctx.mounted) {
                                    setModalState(() => isSubmitting = false);
                                  }
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        '${'error_occurred'.tr()}: $e',
                                        style: const TextStyle(
                                          fontFamily: 'Rabar',
                                        ),
                                      ),
                                      backgroundColor: const Color(0xFFEF4444),
                                    ),
                                  );
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                          disabledBackgroundColor:
                              AppColors.primary.withValues(alpha: 0.6),
                        ),
                        child: isSubmitting
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                isEdit
                                    ? 'admin_banners_save_changes'.tr()
                                    : 'admin_banners_publish'.tr(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontFamily: 'Rabar',
                                  fontSize: 15.5,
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
    titleController.dispose();
    advertiserController.dispose();
    priceController.dispose();
  }

  Widget _modalInput({
    required BuildContext context,
    required TextEditingController controller,
    required String hint,
    required IconData icon,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.getBackground(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.getBorder(context)),
      ),
      child: TextField(
        controller: controller,
        style: TextStyle(
          color: AppColors.getTextTitle(context),
          fontFamily: 'Rabar',
          fontSize: 13.5,
        ),
        decoration: InputDecoration(
          prefixIcon: Icon(
            icon,
            size: 18,
            color: AppColors.getTextSubtitle(context),
          ),
          hintText: hint,
          hintStyle: TextStyle(
            color: AppColors.getTextSubtitle(context),
            fontFamily: 'Rabar',
            fontSize: 13,
          ),
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        ),
      ),
    );
  }

  AdminReportPayload _buildBannersPdfPayload(
    List<dynamic> filteredBanners,
    List<dynamic> activeBanners,
    List<dynamic> archivedBanners,
  ) {
    final lang = Localizations.maybeLocaleOf(context)?.languageCode ?? 'ckb';
    final totalRev =
        filteredBanners.fold<double>(0, (s, b) => s + _bannerPrice(b));
    final activeRev =
        activeBanners.fold<double>(0, (s, b) => s + _bannerPrice(b));
    final archivedRev =
        archivedBanners.fold<double>(0, (s, b) => s + _bannerPrice(b));

    final filterNotes = <String>[];
    if (_selectedDate != null) {
      filterNotes.add(
        'admin_orders_filter_date_note'.tr(
          args: [
            DateFormatUtils.formatShortDate(_selectedDate!, localeCode: lang),
          ],
        ),
      );
    } else if (_selectedDateRange != null) {
      filterNotes.add(
        'admin_orders_filter_date_note'.tr(
          args: [
            '${DateFormatUtils.formatShortDate(_selectedDateRange!.start, localeCode: lang)} - ${DateFormatUtils.formatShortDate(_selectedDateRange!.end, localeCode: lang)}',
          ],
        ),
      );
    }
    if (_selectedWeekday != null) {
      filterNotes.add(
        'admin_orders_filter_day_note'.tr(
          args: [
            DateFormatUtils.weekdayName(_selectedWeekday!, localeCode: lang),
          ],
        ),
      );
    }

    return AdminReportPayload(
      reportTitle: 'admin_banners_pdf_title'.tr(),
      reportSubtitle: 'admin_banners_pdf_sub'.tr(),
      fileNamePrefix: 'Banners_Revenue',
      accentColor: AdminReportPdfService.blue,
      badgeLabel: 'admin_banners_general_account_badge'.tr(),
      filterNotes: filterNotes,
      localeCode: lang,
      kpis: [
        AdminPdfKpi(
          label: 'admin_banners_total_revenue'.tr(),
          value: AdminReportPdfService.formatIqd(totalRev),
          color: AdminReportPdfService.emerald,
        ),
        AdminPdfKpi(
          label: 'admin_banners_active_revenue'.tr(),
          value: AdminReportPdfService.formatIqd(activeRev),
          caption: '${activeBanners.length}',
          color: AdminReportPdfService.blue,
        ),
        AdminPdfKpi(
          label: 'admin_banners_archived_revenue'.tr(),
          value: AdminReportPdfService.formatIqd(archivedRev),
          caption: '${archivedBanners.length}',
          color: AdminReportPdfService.slate,
        ),
      ],
      sections: [
        AdminPdfSection(
          title: 'admin_banners_title'.tr(),
          emptyMessage: 'admin_banners_empty_active'.tr(),
          columns: const [
            AdminPdfColumn(header: 'ID', flex: 0.6),
            AdminPdfColumn(header: 'ناونیشان / خاوەن', flex: 1.8),
            AdminPdfColumn(header: 'ڕۆژ و بەروار', flex: 1.7),
            AdminPdfColumn(header: 'داهات', flex: 1.2),
            AdminPdfColumn(header: 'دۆخ', flex: 1.0),
          ],
          rows: filteredBanners.map((b) {
            final isArch = _isBannerArchived(b);
            final title = (b['title'] ?? '').toString().trim();
            final adv = (b['advertiser_name'] ?? '').toString().trim();
            final label = [
              if (title.isNotEmpty) title,
              if (adv.isNotEmpty) adv,
            ].join(' - ');
            final dtRaw = b['ad_date'] ?? b['created_at'];
            return [
              AdminPdfCell('#${b['id'] ?? ''}', bold: true),
              AdminPdfCell(
                AdminReportPdfService.clean(
                  label.isNotEmpty ? label : 'admin_banners_untitled'.tr(),
                ),
              ),
              AdminPdfCell(
                AdminReportPdfService.clean(
                  DateFormatUtils.formatLocalizedDateTimeWithWeekday12(
                    dtRaw,
                    localeCode: lang,
                    includeTimeIfPresent: false,
                    fallback: '—',
                  ),
                ),
              ),
              AdminPdfCell(
                AdminReportPdfService.formatIqd(_bannerPrice(b)),
                bold: true,
                color: AdminReportPdfService.emerald,
              ),
              AdminPdfCell(
                AdminReportPdfService.clean(
                  isArch
                      ? 'admin_banners_status_archived'.tr()
                      : 'admin_banners_status_active'.tr(),
                ),
                bold: true,
                color: isArch
                    ? AdminReportPdfService.slate
                    : AdminReportPdfService.blue,
              ),
            ];
          }).toList(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Localizations.maybeLocaleOf(context)?.languageCode ?? 'ckb';
    final filtered = _applyDateDayFilter(_banners);
    final activeBanners =
        filtered.where((b) => !_isBannerArchived(b)).toList();
    final archivedBanners =
        filtered.where((b) => _isBannerArchived(b)).toList();

    final totalRev = filtered.fold<double>(0, (s, b) => s + _bannerPrice(b));
    final activeRev =
        activeBanners.fold<double>(0, (s, b) => s + _bannerPrice(b));
    final archivedRev =
        archivedBanners.fold<double>(0, (s, b) => s + _bannerPrice(b));

    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      margin: const EdgeInsetsDirectional.only(end: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.getSurface(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.getBorder(context)),
                      ),
                      child: Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: AppColors.getTextTitle(context),
                        size: 18,
                      ),
                    ),
                  ),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFF3B82F6).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Iconsax.picture_frame,
                      color: Color(0xFF3B82F6),
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'admin_banners_title'.tr(),
                          style: TextStyle(
                            color: AppColors.getTextTitle(context),
                            fontFamily: 'Rabar',
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${'admin_banners_status_active'.tr()} ${activeBanners.length} • ${'admin_banners_status_archived'.tr()} ${archivedBanners.length}',
                          style: TextStyle(
                            color: AppColors.getTextSubtitle(context),
                            fontFamily: 'Rabar',
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AdminPdfActions(
                    compact: true,
                    enabled: !_isLoading,
                    accentColor: const Color(0xFF2563EB),
                    buildPayload: () => _buildBannersPdfPayload(
                      filtered,
                      activeBanners,
                      archivedBanners,
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => _showBannerFormModal(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.add,
                            color: AppColors.primary,
                            size: 17,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'admin_banners_add'.tr(),
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontFamily: 'Rabar',
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ).animate().fadeIn().slideY(begin: -0.08, end: 0),
            ),

            // ── Revenue Summary Strip -> General Accounting ──
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.getSurface(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.getBorder(context)),
                ),
                child: Row(
                  children: [
                    _revenueMetric(
                      label: 'admin_banners_total_revenue'.tr(),
                      value: Currency.format(totalRev),
                      color: const Color(0xFF059669),
                      badge: 'admin_banners_general_account_badge'.tr(),
                    ),
                    Container(
                      width: 1,
                      height: 36,
                      color: AppColors.getBorder(context),
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    _revenueMetric(
                      label: 'admin_banners_active_revenue'.tr(),
                      value: Currency.format(activeRev),
                      color: const Color(0xFF2563EB),
                    ),
                    Container(
                      width: 1,
                      height: 36,
                      color: AppColors.getBorder(context),
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    _revenueMetric(
                      label: 'admin_banners_archived_revenue'.tr(),
                      value: Currency.format(archivedRev),
                      color: AppColors.getTextSubtitle(context),
                    ),
                  ],
                ),
              ),
            ),

            // ── Date & Weekday Filter Bar ──
            _buildDateDayFilterBar(isDark, lang),

            // ── Active vs Old Archive Tabs ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Container(
                height: 46,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.getSurface(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.getBorder(context)),
                ),
                child: TabBar(
                  controller: _tabController,
                  indicator: BoxDecoration(
                    color: const Color(0xFF2563EB),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  labelColor: Colors.white,
                  unselectedLabelColor: AppColors.getTextSubtitle(context),
                  labelStyle: const TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                  ),
                  dividerColor: Colors.transparent,
                  tabs: [
                    Tab(
                      child: Text(
                        '${'admin_banners_tab_active'.tr()} (${activeBanners.length})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Tab(
                      child: Text(
                        '${'admin_banners_tab_archive'.tr()} (${archivedBanners.length})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Tab Lists ──
            Expanded(
              child: _isLoading
                  ? const Center(
                      child:
                          CircularProgressIndicator(color: AppColors.primary),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildBannerList(
                          activeBanners,
                          isArchiveTab: false,
                          lang: lang,
                        ),
                        _buildBannerList(
                          archivedBanners,
                          isArchiveTab: true,
                          lang: lang,
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _revenueMetric({
    required String label,
    required String value,
    required Color color,
    String? badge,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Rabar',
              fontSize: 10,
              color: AppColors.getTextSubtitle(context),
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Rabar',
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
          if (badge != null) ...[
            const SizedBox(height: 2),
            Text(
              badge,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Rabar',
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDateDayFilterBar(bool isDark, String lang) {
    final today = _dayOnly(DateTime.now());
    final isTodaySelected =
        _selectedDate != null && _dayOnly(_selectedDate!) == today;

    final String datePillLabel;
    if (_selectedDate != null) {
      datePillLabel =
          DateFormatUtils.formatShortDate(_selectedDate!, localeCode: lang);
    } else if (_selectedDateRange != null) {
      datePillLabel =
          '${DateFormatUtils.formatShortMonthDay(_selectedDateRange!.start, localeCode: lang)} - ${DateFormatUtils.formatShortMonthDay(_selectedDateRange!.end, localeCode: lang)}';
    } else {
      datePillLabel = 'admin_orders_all_dates'.tr();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.getSurface(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.getBorder(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _filterPill(
                  label: 'admin_orders_today'.tr(),
                  icon: Iconsax.calendar_tick,
                  selected: isTodaySelected,
                  onTap: _toggleTodayFilter,
                  isDark: isDark,
                ),
                _filterPill(
                  label: _selectedDate != null && !isTodaySelected
                      ? datePillLabel
                      : 'admin_orders_pick_date'.tr(),
                  icon: Iconsax.calendar_1,
                  selected: _selectedDate != null && !isTodaySelected,
                  onTap: _pickFilterDate,
                  isDark: isDark,
                ),
                _filterPill(
                  label: _selectedDateRange != null
                      ? datePillLabel
                      : 'admin_orders_pick_range'.tr(),
                  icon: Iconsax.calendar_search,
                  selected: _selectedDateRange != null,
                  onTap: _pickFilterRange,
                  isDark: isDark,
                ),
                if (_hasActiveDateDayFilter)
                  InkWell(
                    onTap: _clearDateDayFilters,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color:
                              const Color(0xFFEF4444).withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.close_rounded,
                            size: 13,
                            color: Color(0xFFEF4444),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'admin_orders_clear_filter'.tr(),
                            style: const TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 30,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _dayChip(
                      label: 'admin_orders_all_days'.tr(),
                      selected: _selectedWeekday == null,
                      onTap: () => setState(() => _selectedWeekday = null),
                      isDark: isDark,
                    ),
                    ..._kurdishWeekOrder.map((wd) {
                      final name = DateFormatUtils.weekdayName(
                        wd,
                        localeCode: lang,
                        shortEnglish: true,
                      );
                      return Padding(
                        padding: const EdgeInsetsDirectional.only(start: 6),
                        child: _dayChip(
                          label: name,
                          selected: _selectedWeekday == wd,
                          onTap: () => setState(() {
                            _selectedWeekday =
                                _selectedWeekday == wd ? null : wd;
                          }),
                          isDark: isDark,
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterPill({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    final bg = selected
        ? const Color(0xFF2563EB).withValues(alpha: isDark ? 0.25 : 0.12)
        : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC));
    final border = selected
        ? const Color(0xFF2563EB).withValues(alpha: 0.45)
        : AppColors.getBorder(context);
    final fg = selected
        ? const Color(0xFF2563EB)
        : AppColors.getTextSubtitle(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Rabar',
                fontSize: 11,
                fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dayChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF2563EB)
              : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected
                ? const Color(0xFF2563EB)
                : AppColors.getBorder(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Rabar',
            fontSize: 11,
            fontWeight: selected ? FontWeight.bold : FontWeight.w600,
            color: selected
                ? Colors.white
                : AppColors.getTextSubtitle(context),
          ),
        ),
      ),
    );
  }

  Widget _buildBannerList(
    List<dynamic> list, {
    required bool isArchiveTab,
    required String lang,
  }) {
    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color:
                    AppColors.getTextSubtitle(context).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isArchiveTab ? Iconsax.archive_1 : Iconsax.picture_frame,
                color: AppColors.getTextSubtitle(context),
                size: 42,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              isArchiveTab
                  ? 'admin_banners_empty_archive'.tr()
                  : 'admin_banners_empty_active'.tr(),
              style: TextStyle(
                color: AppColors.getTextTitle(context),
                fontFamily: 'Rabar',
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchBanners,
      color: AppColors.primary,
      backgroundColor: AppColors.getSurface(context),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 90),
        itemCount: list.length,
        itemBuilder: (context, index) {
          final banner = list[index];
          final bMap = banner is Map<String, dynamic>
              ? banner
              : Map<String, dynamic>.from(banner as Map);
          final title = context.localizedField(
            bMap,
            'title',
            fallback: 'admin_banners_untitled'.tr(),
          );
          final advertiser =
              (bMap['advertiser_name'] ?? '').toString().trim();
          final price = _bannerPrice(bMap);
          final dateLabel = DateFormatUtils.formatLocalizedDateTimeWithWeekday12(
            bMap['ad_date'] ?? bMap['created_at'],
            localeCode: lang,
            includeTimeIfPresent: false,
          );
          final endRaw = (bMap['end_date'] ?? '').toString().trim();
          final endFormatted = endRaw.isNotEmpty
              ? DateFormatUtils.formatIsoShortDate(endRaw, localeCode: lang)
              : '';
          final isArch = _isBannerArchived(bMap);

          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: AppColors.getSurface(context),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.getBorder(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (bMap['image_path'] != null &&
                    bMap['image_path'].toString().isNotEmpty)
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(19),
                    ),
                    child: Builder(
                      builder: (context) {
                        final imgPath = bMap['image_path'].toString();
                        final url = ApiClient.getImageUrl(imgPath);
                        if (url.isEmpty || imgPath.startsWith('assets/')) {
                          return Container(
                            height: 150,
                            color: AppColors.primary.withValues(alpha: 0.1),
                            child: const Center(
                              child: Icon(
                                Icons.image_outlined,
                                color: AppColors.primary,
                                size: 40,
                              ),
                            ),
                          );
                        }
                        return Image.network(
                          url,
                          height: 150,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (c, e, s) => Container(
                            height: 150,
                            color: AppColors.getBackground(context),
                            child: Center(
                              child: Icon(
                                Icons.image_not_supported,
                                color: AppColors.getBorder(context),
                                size: 38,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Status + Price + Date badges
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: (isArch
                                      ? const Color(0xFF64748B)
                                      : const Color(0xFF2563EB))
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              isArch
                                  ? 'admin_banners_status_archived'.tr()
                                  : 'admin_banners_status_active'.tr(),
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: isArch
                                    ? const Color(0xFF64748B)
                                    : const Color(0xFF2563EB),
                              ),
                            ),
                          ),
                          if (price > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${Currency.format(price)} • ${'admin_banners_general_account_badge'.tr()}',
                                style: const TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF059669),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        title,
                        style: TextStyle(
                          color: AppColors.getTextTitle(context),
                          fontFamily: 'Rabar',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (advertiser.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          advertiser,
                          style: TextStyle(
                            color: AppColors.getTextSubtitle(context),
                            fontFamily: 'Rabar',
                            fontSize: 12,
                          ),
                        ),
                      ],
                      if (dateLabel.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(
                              Iconsax.calendar_1,
                              size: 13.5,
                              color: Color(0xFF2563EB),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                endFormatted.isNotEmpty
                                    ? '$dateLabel (${'admin_banners_ends_on'.tr(args: [endFormatted])})'
                                    : dateLabel,
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 11.5,
                                  color: AppColors.getTextSubtitle(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () =>
                                  _toggleArchiveBanner(bMap, !isArch),
                              icon: Icon(
                                isArch
                                    ? Iconsax.refresh_left_square
                                    : Iconsax.archive_add,
                                size: 15,
                              ),
                              label: Text(
                                isArch
                                    ? 'admin_banners_restore_btn'.tr()
                                    : 'admin_banners_archive_btn'.tr(),
                                style: const TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: isArch
                                    ? const Color(0xFF2563EB)
                                    : const Color(0xFF475569),
                                side: BorderSide(
                                  color: AppColors.getBorder(context),
                                ),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _showBannerFormModal(existing: bMap),
                            icon: const Icon(Iconsax.edit_2, size: 15),
                            label: Text(
                              'admin_banners_edit_btn'.tr(),
                              style: const TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: BorderSide(
                                color: AppColors.getBorder(context),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => _deleteBanner(
                              int.tryParse('${bMap['id']}') ?? 0,
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: AppColors.error.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Iconsax.trash,
                                color: AppColors.error,
                                size: 17,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ).animate(delay: Duration(milliseconds: index * 40)).fadeIn();
        },
      ),
    );
  }
}
