import 'dart:convert';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import 'admin_app_bar.dart';
import 'admin_ui.dart';

class AdminAccountScreen extends StatefulWidget {
  final Map<String, dynamic>? initialAccountOverride;

  const AdminAccountScreen({
    super.key,
    this.initialAccountOverride,
  });

  @override
  State<AdminAccountScreen> createState() => _AdminAccountScreenState();
}

class _AdminAccountScreenState extends State<AdminAccountScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _currentPassController = TextEditingController();
  final _newPassController = TextEditingController();
  final _confirmPassController = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  String _roleLabel = '';

  @override
  void initState() {
    super.initState();
    if (widget.initialAccountOverride != null) {
      _applyAccount(widget.initialAccountOverride!);
      _isLoading = false;
    } else {
      _loadProfile();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _currentPassController.dispose();
    _newPassController.dispose();
    _confirmPassController.dispose();
    super.dispose();
  }

  void _applyAccount(Map<String, dynamic> data) {
    _nameController.text = (data['name'] ?? '').toString();
    _phoneController.text = (data['phone'] ?? '').toString();
    _emailController.text = (data['email'] ?? '').toString();
    _roleLabel = (data['role_label'] ?? data['role'] ?? '').toString();
  }

  Future<void> _loadProfile() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _nameController.text = prefs.getString('user_name') ?? '';
        _phoneController.text = prefs.getString('user_phone') ?? '';
        _emailController.text = prefs.getString('user_email') ?? '';
      });
    }

    try {
      final res = await ApiClient.get('/admin/me/profile');
      if (mounted) {
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          if (decoded is Map<String, dynamic>) {
            _applyAccount(decoded);
          } else if (decoded is Map) {
            _applyAccount(Map<String, dynamic>.from(decoded));
          }
        }
        setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final email = _emailController.text.trim();
    final currentPass = _currentPassController.text;
    final newPass = _newPassController.text;
    final confirmPass = _confirmPassController.text;

    if (newPass.isNotEmpty || confirmPass.isNotEmpty) {
      if (currentPass.isEmpty) {
        AdminUi.toast(
          context,
          'admin_account_current_required'.tr(),
          isError: true,
        );
        return;
      }
      if (newPass.length < 6) {
        AdminUi.toast(
          context,
          'admin_account_password_short'.tr(),
          isError: true,
        );
        return;
      }
      if (newPass != confirmPass) {
        AdminUi.toast(
          context,
          'admin_account_password_mismatch'.tr(),
          isError: true,
        );
        return;
      }
    }

    setState(() => _isSaving = true);
    try {
      final body = <String, dynamic>{
        'name': name,
        'phone': phone,
        'email': email.isEmpty ? null : email,
      };
      if (newPass.isNotEmpty) {
        body['current_password'] = currentPass;
        body['password'] = newPass;
        body['password_confirmation'] = confirmPass;
      }

      final res = await ApiClient.put('/admin/me/profile', body: body);
      if (!mounted) return;

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final user = decoded is Map && decoded['user'] is Map
            ? Map<String, dynamic>.from(decoded['user'] as Map)
            : <String, dynamic>{'name': name, 'phone': phone, 'email': email};

        final prefs = await SharedPreferences.getInstance();
        if ((user['name'] ?? '').toString().isNotEmpty) {
          await prefs.setString('user_name', user['name'].toString());
        }
        if ((user['phone'] ?? '').toString().isNotEmpty) {
          await prefs.setString('user_phone', user['phone'].toString());
        }
        if (user['email'] != null) {
          await prefs.setString('user_email', user['email'].toString());
        }

        _currentPassController.clear();
        _newPassController.clear();
        _confirmPassController.clear();
        if (!mounted) return;
        AdminUi.toast(context, 'admin_account_updated_ok'.tr());
        setState(() => _isSaving = false);
      } else {
        setState(() => _isSaving = false);
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        AdminUi.toast(context, '$e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AdminAppBar(
        title: 'admin_account_title'.tr(),
        subtitle: _roleLabel.isNotEmpty
            ? _roleLabel
            : 'admin_account_subtitle'.tr(),
        icon: Iconsax.user_edit,
        iconColor: const Color(0xFF2563EB),
        iconBackgroundColor: const Color(0xFFEFF6FF),
        showBackButton: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.getSurface(context),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.getBorder(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AdminUi.label('full_name'.tr()),
                        const SizedBox(height: 6),
                        AdminUi.input(
                          controller: _nameController,
                          hint: 'Yahya Admin',
                        ),
                        const SizedBox(height: 14),
                        AdminUi.label('phone_number'.tr()),
                        const SizedBox(height: 6),
                        AdminUi.input(
                          controller: _phoneController,
                          hint: '07506148003',
                          keyboard: TextInputType.phone,
                        ),
                        const SizedBox(height: 14),
                        AdminUi.label('admin_account_email'.tr()),
                        const SizedBox(height: 6),
                        AdminUi.input(
                          controller: _emailController,
                          hint: 'admin@drroom.com',
                          keyboard: TextInputType.emailAddress,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.getSurface(context),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.getBorder(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Iconsax.lock_1,
                              color: Color(0xFF2563EB),
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'admin_account_password_section'.tr(),
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.getTextTitle(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        AdminUi.label('admin_account_current_password'.tr()),
                        const SizedBox(height: 6),
                        _passwordInput(
                          controller: _currentPassController,
                          obscure: _obscureCurrent,
                          onToggle: () => setState(
                            () => _obscureCurrent = !_obscureCurrent,
                          ),
                        ),
                        const SizedBox(height: 14),
                        AdminUi.label('admin_account_new_password'.tr()),
                        const SizedBox(height: 6),
                        _passwordInput(
                          controller: _newPassController,
                          obscure: _obscureNew,
                          onToggle: () =>
                              setState(() => _obscureNew = !_obscureNew),
                        ),
                        const SizedBox(height: 14),
                        AdminUi.label('admin_account_confirm_password'.tr()),
                        const SizedBox(height: 6),
                        _passwordInput(
                          controller: _confirmPassController,
                          obscure: _obscureConfirm,
                          onToggle: () => setState(
                            () => _obscureConfirm = !_obscureConfirm,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'save_changes'.tr(),
                              style: const TextStyle(
                                fontFamily: 'Rabar',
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
  }

  Widget _passwordInput({
    required TextEditingController controller,
    required bool obscure,
    required VoidCallback onToggle,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF0F172A)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.getBorder(context)),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        style: TextStyle(
          fontFamily: 'Rabar',
          fontSize: 13.5,
          color: AppColors.getTextTitle(context),
        ),
        decoration: InputDecoration(
          hintText: '••••••••',
          hintStyle: TextStyle(
            color: AppColors.getTextSubtitle(context),
            fontSize: 13,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          suffixIcon: IconButton(
            onPressed: onToggle,
            icon: Icon(
              obscure ? Iconsax.eye_slash : Iconsax.eye,
              size: 18,
              color: AppColors.getTextSubtitle(context),
            ),
          ),
        ),
      ),
    );
  }
}
