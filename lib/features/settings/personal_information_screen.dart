import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/services/health_profile_service.dart';

class PersonalInformationScreen extends StatefulWidget {
  const PersonalInformationScreen({super.key});

  @override
  State<PersonalInformationScreen> createState() =>
      _PersonalInformationScreenState();
}

class _PersonalInformationScreenState extends State<PersonalInformationScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _dobController = TextEditingController();
  final TextEditingController _currentPasswordController = TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();

  String _selectedGender = 'Female';
  bool _isLoading = false;
  bool _showPasswordFields = false;
  File? _selectedImage;
  String? _profileImageUrl;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    final prefs = await SharedPreferences.getInstance();
    final healthProfile = await HealthProfileService.loadHealthProfile();

    setState(() {
      _nameController.text = prefs.getString('user_name') ?? '';
      _phoneController.text = prefs.getString('user_phone') ?? '';
      _selectedGender = healthProfile.gender ?? 'Female';
      _dobController.text = prefs.getString('user_dob') ?? '';
      _profileImageUrl = prefs.getString('user_profile_image');
    });

    try {
      final response = await ApiClient.get('/user');
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final u = data['user'];
        if (mounted && u != null) {
          setState(() {
            if ((u['name'] ?? '').toString().isNotEmpty) {
              _nameController.text = u['name'];
            }
            if ((u['phone'] ?? '').toString().isNotEmpty) {
              _phoneController.text = u['phone'];
            }
            if ((u['gender'] ?? '').toString().isNotEmpty) {
              _selectedGender = u['gender'];
            }
            if ((u['dob'] ?? '').toString().isNotEmpty) {
              _dobController.text = u['dob'];
            }
            if ((u['profile_image'] ?? '').toString().isNotEmpty) {
              _profileImageUrl = u['profile_image'];
              prefs.setString('user_profile_image', _profileImageUrl!);
            }
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final source = await showAppModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => AppBottomSheetContainer(
        horizontalPadding: 20,
        topPadding: 14,
        extraBottomPadding: 20,
        topRadius: 24,
        showDragHandle: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            Text(
              'profile_photo_select'.tr(),
              style: TextStyle(
                fontFamily: 'Rabar',
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.getTextTitle(ctx),
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Iconsax.gallery, color: Color(0xFF3B82F6)),
              title: Text(
                'gallery_option'.tr(),
                style: TextStyle(
                  fontFamily: 'Rabar',
                  color: AppColors.getTextTitle(ctx),
                ),
              ),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Iconsax.camera, color: Color(0xFF10B981)),
              title: Text(
                'camera_option'.tr(),
                style: TextStyle(
                  fontFamily: 'Rabar',
                  color: AppColors.getTextTitle(ctx),
                ),
              ),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
          ],
        ),
      ),
    );

    if (source != null) {
      final picked = await picker.pickImage(source: source, imageQuality: 85);
      if (picked != null) {
        setState(() {
          _selectedImage = File(picked.path);
        });
      }
    }
  }

  Future<void> _saveChanges() async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final dob = _dobController.text.trim();
    final currentPass = _currentPasswordController.text;
    final newPass = _newPasswordController.text;
    final confirmPass = _confirmPasswordController.text;

    if (newPass.isNotEmpty || confirmPass.isNotEmpty) {
      if (currentPass.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'admin_account_current_required'.tr(),
              style: const TextStyle(fontFamily: 'Rabar', color: Colors.white),
            ),
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      if (newPass.length < 6) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'admin_account_password_short'.tr(),
              style: const TextStyle(fontFamily: 'Rabar', color: Colors.white),
            ),
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      if (newPass != confirmPass) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'admin_account_password_mismatch'.tr(),
              style: const TextStyle(fontFamily: 'Rabar', color: Colors.white),
            ),
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    setState(() => _isLoading = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_name', name);
      if (phone.isNotEmpty) {
        await prefs.setString('user_phone', phone);
      }
      await prefs.setString('user_dob', dob);

      final existingProfile = await HealthProfileService.loadHealthProfile();
      final healthProfile = HealthProfile(
        gender: _selectedGender,
        bloodType: existingProfile.bloodType,
        age: existingProfile.age,
      );
      await HealthProfileService.saveHealthProfile(healthProfile);

      final apiBodyMultipart = <String, String>{
        'name': name,
        if (phone.isNotEmpty) 'phone': phone,
        'dob': dob,
        'gender': _selectedGender,
        if (newPass.isNotEmpty) 'current_password': currentPass,
        if (newPass.isNotEmpty) 'password': newPass,
        if (newPass.isNotEmpty) 'password_confirmation': confirmPass,
        if (existingProfile.bloodType != null) 'blood_type': existingProfile.bloodType!,
        if (existingProfile.age != null) 'age': existingProfile.age!.toString(),
      };

      final apiBodyJson = {
        'name': name,
        if (phone.isNotEmpty) 'phone': phone,
        'dob': dob,
        'gender': _selectedGender,
        if (newPass.isNotEmpty) 'current_password': currentPass,
        if (newPass.isNotEmpty) 'password': newPass,
        if (newPass.isNotEmpty) 'password_confirmation': confirmPass,
        if (existingProfile.bloodType != null) 'blood_type': existingProfile.bloodType,
        if (existingProfile.age != null) 'age': existingProfile.age,
      };

      bool savedOnServer = false;
      String? errorMessage;

      if (_selectedImage != null) {
        try {
          final response = await ApiClient.uploadMultipart(
            '/user',
            fields: apiBodyMultipart,
            fileField: 'profile_image',
            filePath: _selectedImage!.path,
          );
          if (response.statusCode == 200 || response.statusCode == 201) {
            savedOnServer = true;
            await prefs.setString('user_profile_image', _selectedImage!.path);
            final data = jsonDecode(response.body);
            final user = data is Map ? data['user'] : null;
            if (user is Map && user['profile_image'] != null) {
              await prefs.setString('user_profile_image', user['profile_image'].toString());
            }
          } else {
            final data = jsonDecode(response.body);
            errorMessage = data is Map ? data['message']?.toString() : null;
          }
        } catch (e) {
          debugPrint('Upload profile error: $e');
          errorMessage = e.toString();
        }
      } else {
        try {
          final response = await ApiClient.put('/user', body: apiBodyJson);
          if (response.statusCode == 200 || response.statusCode == 201) {
            savedOnServer = true;
          } else {
            final data = jsonDecode(response.body);
            errorMessage = data is Map ? data['message']?.toString() : null;
          }
        } catch (e) {
          debugPrint('Update profile error: $e');
          errorMessage = e.toString();
        }
      }

      if (mounted) {
        if (!savedOnServer) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                errorMessage ?? 'هەڵەیەک ڕوویدا لە نوێکردنەوەی پڕۆفایل',
                style: const TextStyle(fontFamily: 'Rabar', color: Colors.white),
              ),
              backgroundColor: const Color(0xFFEF4444),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          );
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'profile_updated_success'.tr(),
              style: const TextStyle(fontFamily: 'Rabar', color: Colors.white),
            ),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );

        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'هەڵەیەک ڕوویدا لە نوێکردنەوەی پڕۆفایل',
              style: TextStyle(fontFamily: 'Rabar', color: Colors.white),
            ),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _dobController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      appBar: AppBar(
        backgroundColor: AppColors.getBackground(context),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(
            Icons.chevron_left_rounded,
            color: AppColors.getTextTitle(context),
            size: 32,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'personal_information'.tr(),
          style: TextStyle(
            fontFamily: 'Rabar',
            color: AppColors.getTextTitle(context),
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Profile Image Picker
            Center(
              child: GestureDetector(
                onTap: _pickImage,
                child: Stack(
                  children: [
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF3B82F6),
                          width: 3,
                        ),
                        image: DecorationImage(
                          image: _selectedImage != null
                              ? FileImage(_selectedImage!) as ImageProvider
                              : (ApiClient.getImageProvider(_profileImageUrl) ??
                                  const AssetImage('assets/images/default_avatar_3d.png')),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      bottom: 0,
                      end: 0,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF3B82F6),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.getBackground(context),
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Iconsax.camera,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Form Fields
            _buildInputField(
              label: 'full_name'.tr(),
              controller: _nameController,
              icon: Iconsax.user,
            ),
            const SizedBox(height: 16),


            _buildInputField(
              label: 'phone_number'.tr(),
              controller: _phoneController,
              icon: Iconsax.call,
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 16),

            _buildInputField(
              label: 'date_of_birth'.tr(),
              controller: _dobController,
              icon: Iconsax.calendar_1,
              readOnly: true,
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: DateTime.now().subtract(const Duration(days: 365 * 20)),
                  firstDate: DateTime(1900),
                  lastDate: DateTime.now(),
                );
                if (date != null) {
                  _dobController.text = DateFormat('yyyy-MM-dd').format(date);
                }
              },
            ),
            const SizedBox(height: 16),

            // Gender Selector
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'gender'.tr(),
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    color: AppColors.getTextTitle(context),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildGenderOption(
                        title: 'male'.tr(),
                        value: 'Male',
                        selected: _selectedGender == 'Male',
                        onTap: () => setState(() => _selectedGender = 'Male'),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _buildGenderOption(
                        title: 'female'.tr(),
                        value: 'Female',
                        selected: _selectedGender == 'Female',
                        onTap: () => setState(() => _selectedGender = 'Female'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Optional Password Update Section
            Container(
              decoration: BoxDecoration(
                color: AppColors.getSurface(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.getBorder(context)),
              ),
              child: Column(
                children: [
                  Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      onTap: () => setState(
                        () => _showPasswordFields = !_showPasswordFields,
                      ),
                      leading: const Icon(Iconsax.lock_1, color: Color(0xFF3B82F6), size: 20),
                      title: Text(
                        'admin_account_password_section'.tr(),
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.getTextTitle(context),
                        ),
                      ),
                      trailing: Icon(
                        _showPasswordFields
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: AppColors.getTextSubtitle(context),
                      ),
                    ),
                  ),
                  if (_showPasswordFields)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                        children: [
                          _buildInputField(
                            label: 'admin_account_current_password'.tr(),
                            controller: _currentPasswordController,
                            icon: Iconsax.key,
                            obscureText: true,
                          ),
                          const SizedBox(height: 12),
                          _buildInputField(
                            label: 'admin_account_new_password'.tr(),
                            controller: _newPasswordController,
                            icon: Iconsax.lock,
                            obscureText: true,
                          ),
                          const SizedBox(height: 12),
                          _buildInputField(
                            label: 'admin_account_confirm_password'.tr(),
                            controller: _confirmPasswordController,
                            icon: Iconsax.lock_circle,
                            obscureText: true,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Save Button
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _saveChanges,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF3B82F6),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      )
                    : Text(
                        'save_changes'.tr(),
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    bool readOnly = false,
    bool obscureText = false,
    TextInputType? keyboardType,
    VoidCallback? onTap,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Rabar',
            color: AppColors.getTextTitle(context),
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: AppColors.getSurface(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.getBorder(context)),
          ),
          child: TextField(
            controller: controller,
            readOnly: readOnly,
            obscureText: obscureText,
            keyboardType: keyboardType,
            onTap: onTap,
            style: TextStyle(
              fontFamily: 'Rabar',
              color: AppColors.getTextTitle(context),
              fontSize: 16,
            ),
            decoration: InputDecoration(
              prefixIcon: Icon(icon, color: const Color(0xFF94A3B8), size: 20),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 16,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGenderOption({
    required String title,
    required String value,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF3B82F6).withValues(alpha: 0.1)
              : AppColors.getSurface(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? const Color(0xFF3B82F6)
                : AppColors.getBorder(context),
            width: selected ? 2 : 1,
          ),
        ),
        child: Center(
          child: Text(
            title,
            style: TextStyle(
              fontFamily: 'Rabar',
              color: selected
                  ? const Color(0xFF3B82F6)
                  : AppColors.getTextTitle(context),
              fontSize: 16,
              fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }
}