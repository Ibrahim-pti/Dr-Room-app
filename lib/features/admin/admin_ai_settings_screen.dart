import 'dart:convert';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import 'admin_app_bar.dart';
import 'admin_ui.dart';

/// Admin panel screen to manage Gemini AI API key(s) and active model
/// directly from the mobile app without editing server `.env` files.
/// Zero BoxShadow.
class AdminAiSettingsScreen extends StatefulWidget {
  final Map<String, dynamic>? initialData;

  const AdminAiSettingsScreen({super.key, this.initialData});

  @override
  State<AdminAiSettingsScreen> createState() => _AdminAiSettingsScreenState();
}

class _AdminAiSettingsScreenState extends State<AdminAiSettingsScreen> {
  static const _accent = Color(0xFF2563EB);
  static const _defaultModels = <String>[
    'gemini-3.5-flash-lite',
    'gemini-3.1-flash-lite',
    'gemini-flash-lite-latest',
    'gemini-flash-latest',
    'gemini-2.5-flash',
    'gemini-2.5-flash-lite',
  ];

  final TextEditingController _apiKeyCtrl = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isTesting = false;
  bool _obscureKey = true;
  String? _error;

  bool _hasGeminiKey = false;
  String _source = 'none';
  int _keysCount = 0;
  List<String> _maskedKeys = const [];
  String _selectedModel = 'gemini-3.5-flash-lite';
  List<String> _availableModels = _defaultModels;
  bool _groqConfigured = false;
  bool _mistralConfigured = false;
  bool _envFallbackAvailable = false;
  String? _testResultMsg;
  bool? _testResultOk;

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      _applyData(widget.initialData!);
      _isLoading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  void _applyData(Map<String, dynamic> data) {
    _hasGeminiKey = data['has_gemini_key'] == true;
    _source = (data['source'] ?? 'none').toString();
    _keysCount = int.tryParse('${data['keys_count'] ?? 0}') ?? 0;
    _maskedKeys = (data['masked_keys'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();
    final models = (data['available_models'] as List? ?? const [])
        .map((e) => e.toString())
        .where((s) => s.isNotEmpty)
        .toList();
    _availableModels = models.isNotEmpty ? models : _defaultModels;
    final model = (data['vision_model'] ?? '').toString().trim();
    _selectedModel = model.isNotEmpty
        ? model
        : (_availableModels.isNotEmpty
              ? _availableModels.first
              : 'gemini-3.5-flash-lite');
    _groqConfigured = data['groq_configured'] == true;
    _mistralConfigured = data['mistral_configured'] == true;
    _envFallbackAvailable = data['env_fallback_available'] == true;
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ApiClient.get('/admin/ai-settings');
      if (!mounted) return;
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final data = decoded is Map && decoded['data'] is Map
            ? Map<String, dynamic>.from(decoded['data'] as Map)
            : <String, dynamic>{};
        setState(() {
          _applyData(data);
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = AdminUi.readError(res);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _save({bool clearDatabaseKey = false}) async {
    setState(() {
      _isSaving = true;
      _testResultMsg = null;
    });
    try {
      final rawKey = _apiKeyCtrl.text.trim();
      final res = await ApiClient.post(
        '/admin/ai-settings',
        body: {
          if (!clearDatabaseKey && rawKey.isNotEmpty) 'gemini_api_key': rawKey,
          'vision_model': _selectedModel,
          'clear_gemini_key': clearDatabaseKey,
        },
      );
      if (!mounted) return;
      if (res.statusCode == 200 || res.statusCode == 201) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          _applyData(Map<String, dynamic>.from(decoded['data'] as Map));
        }
        _apiKeyCtrl.clear();
        AdminUi.toast(
          context,
          clearDatabaseKey
              ? 'admin_ai_cleared_toast'.tr()
              : 'admin_ai_saved_toast'.tr(),
        );
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _testKey() async {
    setState(() {
      _isTesting = true;
      _testResultMsg = null;
      _testResultOk = null;
    });
    try {
      final rawKey = _apiKeyCtrl.text.trim();
      final res = await ApiClient.post(
        '/admin/ai-settings/test',
        body: {
          if (rawKey.isNotEmpty) 'gemini_api_key': rawKey,
          'vision_model': _selectedModel,
        },
      );
      if (!mounted) return;
      final decoded = jsonDecode(res.body);
      final ok = res.statusCode == 200 && decoded['success'] == true;
      final msg = (decoded is Map && decoded['message'] != null)
          ? decoded['message'].toString()
          : AdminUi.readError(res);
      setState(() {
        _testResultOk = ok;
        _testResultMsg = msg;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _testResultOk = false;
          _testResultMsg = '$e';
        });
      }
    } finally {
      if (mounted) setState(() => _isTesting = false);
    }
  }

  String _sourceLabel() {
    return switch (_source) {
      'database' => 'admin_ai_source_db'.tr(),
      'env' => 'admin_ai_source_env'.tr(),
      _ => 'admin_ai_source_none'.tr(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = AppColors.getSurface(context);
    final border = AppColors.getBorder(context);
    final titleColor = AppColors.getTextTitle(context);
    final subColor = AppColors.getTextSubtitle(context);

    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      appBar: AdminAppBar(
        title: 'admin_ai_title'.tr(),
        subtitle: 'admin_ai_subtitle'.tr(),
        icon: Iconsax.cpu_setting,
        iconColor: _accent,
        iconBackgroundColor: _accent.withValues(alpha: 0.12),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Iconsax.warning_2,
                      color: Color(0xFFDC2626),
                      size: 36,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: AdminUi.subtitle,
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: _load,
                      icon: const Icon(Iconsax.refresh, size: 16),
                      label: const Text(
                        'دووبارە هەوڵدان',
                        style: TextStyle(fontFamily: 'Rabar'),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: Colors.white,
                        elevation: 0,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  MediaQuery.of(context).padding.bottom + 24,
                ),
                children: [
                  // Status card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color:
                                    (_hasGeminiKey
                                            ? const Color(0xFF10B981)
                                            : const Color(0xFFEF4444))
                                        .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                _hasGeminiKey
                                    ? Iconsax.shield_tick
                                    : Iconsax.warning_2,
                                color: _hasGeminiKey
                                    ? const Color(0xFF059669)
                                    : const Color(0xFFDC2626),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _hasGeminiKey
                                        ? 'admin_ai_status_active'.tr()
                                        : 'admin_ai_status_missing'.tr(),
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.bold,
                                      color: titleColor,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${'admin_ai_source_label'.tr()}: ${_sourceLabel()}',
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 12,
                                      color: subColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_keysCount > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _accent.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'admin_ai_keys_badge'.tr(
                                    args: ['$_keysCount'],
                                  ),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: _accent,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (_maskedKeys.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: _maskedKeys
                                .map(
                                  (k) => Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF0F172A)
                                          : const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(9),
                                      border: Border.all(color: border),
                                    ),
                                    child: Directionality(
                                      textDirection: TextDirection.ltr,
                                      child: Text(
                                        k,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: titleColor,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _providerBadge(
                              'Groq',
                              _groqConfigured,
                              isDark,
                              border,
                            ),
                            _providerBadge(
                              'Mistral',
                              _mistralConfigured,
                              isDark,
                              border,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // API Key Input Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'admin_ai_key_input_label'.tr(),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: titleColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'admin_ai_key_input_hint'.tr(),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11.5,
                            color: subColor,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: TextField(
                            controller: _apiKeyCtrl,
                            obscureText: _obscureKey,
                            maxLines: _obscureKey ? 1 : 3,
                            minLines: 1,
                            style: TextStyle(
                              fontSize: 13,
                              color: titleColor,
                            ),
                            decoration: InputDecoration(
                              hintText: 'AIzaSy..., AIzaSy...',
                              filled: true,
                              fillColor: isDark
                                  ? const Color(0xFF0F172A)
                                  : const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: border),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: _accent,
                                  width: 1.4,
                                ),
                              ),
                              suffixIcon: IconButton(
                                onPressed: () =>
                                    setState(() => _obscureKey = !_obscureKey),
                                icon: Icon(
                                  _obscureKey ? Iconsax.eye : Iconsax.eye_slash,
                                  size: 18,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'admin_ai_model_label'.tr(),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: titleColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _availableModels.map((m) {
                              final selected = _selectedModel == m;
                              return ChoiceChip(
                                label: Text(
                                  m,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: selected
                                        ? Colors.white
                                        : titleColor,
                                  ),
                                ),
                                selected: selected,
                                selectedColor: _accent,
                                backgroundColor: isDark
                                    ? const Color(0xFF0F172A)
                                    : const Color(0xFFF8FAFC),
                                side: BorderSide(
                                  color: selected ? _accent : border,
                                ),
                                elevation: 0,
                                pressElevation: 0,
                                onSelected: (_) =>
                                    setState(() => _selectedModel = m),
                              );
                            }).toList(),
                          ),
                        ),
                        if (_testResultMsg != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color:
                                  (_testResultOk == true
                                          ? const Color(0xFF10B981)
                                          : const Color(0xFFEF4444))
                                      .withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color:
                                    (_testResultOk == true
                                            ? const Color(0xFF10B981)
                                            : const Color(0xFFEF4444))
                                        .withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              _testResultMsg!,
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: _testResultOk == true
                                    ? const Color(0xFF047857)
                                    : const Color(0xFFB91C1C),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: (_isTesting || _isSaving)
                                    ? null
                                    : _testKey,
                                icon: _isTesting
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Iconsax.flash_1, size: 17),
                                label: Text(
                                  'admin_ai_test_btn'.tr(),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _accent,
                                  side: BorderSide(
                                    color: _accent.withValues(alpha: 0.5),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: (_isSaving || _isTesting)
                                    ? null
                                    : () => _save(),
                                icon: _isSaving
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.check_circle_rounded,
                                        size: 18,
                                      ),
                                label: Text(
                                  'admin_ai_save_btn'.tr(),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _accent,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_source == 'database') ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _isSaving
                                ? null
                                : () async {
                                    final ok = await AdminUi.confirm(
                                      context,
                                      title: 'admin_ai_clear_title'.tr(),
                                      message: _envFallbackAvailable
                                          ? 'admin_ai_clear_msg_env'.tr()
                                          : 'admin_ai_clear_msg_empty'.tr(),
                                      confirmLabel: 'admin_ai_clear_btn'.tr(),
                                    );
                                    if (ok) {
                                      await _save(clearDatabaseKey: true);
                                    }
                                  },
                            icon: const Icon(Iconsax.trash, size: 16),
                            label: Text(
                              'admin_ai_clear_btn'.tr(),
                              style: const TextStyle(
                                fontFamily: 'Rabar',
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFDC2626),
                              side: BorderSide(
                                color: const Color(0xFFDC2626)
                                    .withValues(alpha: 0.4),
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: 11,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Guide card
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Iconsax.info_circle,
                          size: 18,
                          color: Color(0xFF1D4ED8),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'admin_ai_info_tip'.tr(),
                            style: const TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 12,
                              height: 1.5,
                              color: Color(0xFF1E3A8A),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _providerBadge(
    String name,
    bool active,
    bool isDark,
    Color border,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: active
            ? const Color(0xFF10B981).withValues(alpha: 0.1)
            : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: active
              ? const Color(0xFF10B981).withValues(alpha: 0.35)
              : border,
        ),
      ),
      child: Text(
        '$name: ${(active ? 'admin_ai_configured_yes' : 'admin_ai_configured_no').tr()}',
        style: TextStyle(
          fontFamily: 'Rabar',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: active ? const Color(0xFF047857) : const Color(0xFF64748B),
        ),
      ),
    );
  }
}
