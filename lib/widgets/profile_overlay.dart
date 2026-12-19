import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:provider/provider.dart';
import '../core/auth/auth_controller.dart';
import '../core/utils/platform_utils.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_text_styles.dart';
import '../core/providers/account_provider.dart';
import '../core/models/user_account.dart';
import '../core/services/local_storage_service.dart';
import 'profile_avatar.dart';
import 'neumorphic_card.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/notifiers/auth_notifier.dart';
import '../screens/legal/legal_documents_page.dart';
import '../manage_account_api_bundle/screens/manage_account_screen.dart';

class ProfileOverlay extends StatelessWidget {
  const ProfileOverlay({super.key});

  void _showFeedback(BuildContext context, String message) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }



  Future<void> _performSignOut(BuildContext context) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final accountProvider = context.read<AccountProvider>();
    final authNotifier = context.read<AuthNotifier>();
    final navigator = Navigator.of(context);
    await container.read(authControllerProvider.notifier).signOut(
      onClearLocalCaches: () async {
        accountProvider.clearAccounts();
        await authNotifier.logout();
      },
    );
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Future<void> _performSignOutCurrent(BuildContext context) async {
    final accountProvider = context.read<AccountProvider>();
    final authNotifier = context.read<AuthNotifier>();
    final navigator = Navigator.of(context);
    final container = ProviderScope.containerOf(context, listen: false);

    final hasRemaining = await accountProvider.signOutCurrentAccount(
      authNotifier: authNotifier,
    );
    if (!hasRemaining) {
      await container.read(authControllerProvider.notifier).signOut();
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AccountProvider>().selectedAccount;
    if (user == null) return const SizedBox.shrink();

    return Material(
      color: Colors.transparent,
      child: NeumorphicCard(
        borderRadius: 24,
        padding: const EdgeInsets.all(24),
        child: SizedBox(
          width: 260,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                children: [
                  ProfileAvatar(
                    letter: user.avatarLetter,
                    size: 64,
                    imagePath: user.profileImagePath,
                    imageUrl: user.avatarUrl,
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: GestureDetector(
                      onTap: () async {
                        try {
                          String? pickedPath;
                          if (PlatformUtils.isMobile) {
                            final picker = ImagePicker();
                            final XFile? image = await picker.pickImage(
                              source: ImageSource.gallery,
                              imageQuality: 85,
                            );
                            if (image != null) {
                              pickedPath = image.path;
                            }
                          } else {
                            final result = await FilePicker.platform.pickFiles(
                              type: FileType.image,
                            );
                            if (result != null &&
                                result.files.isNotEmpty &&
                                result.files.single.path != null) {
                              pickedPath = result.files.single.path;
                            }
                          }

                          if (pickedPath != null && pickedPath.isNotEmpty) {
                            String savePath = pickedPath;
                            try {
                              final File tempFile = File(pickedPath);
                              if (tempFile.existsSync()) {
                                final String parentPath = tempFile.parent.path;
                                final Directory targetDir = Directory('$parentPath/b2auth_avatars');
                                if (!targetDir.existsSync()) {
                                  targetDir.createSync(recursive: true);
                                }
                                final String newPath = '${targetDir.path}/avatar_${user.id.replaceAll('-', '_')}.jpg';
                                final File copiedFile = tempFile.copySync(newPath);
                                savePath = copiedFile.path;
                              }
                            } catch (copyErr) {
                              debugPrint('Avatar copy note: $copyErr');
                            }

                            user.profileImagePath = savePath;
                            user.avatarUrl = savePath;
                            LocalStorageService.setString('profile_image_${user.id}', savePath);
                            LocalStorageService.setString('profile_image_${user.email.trim().toLowerCase()}', savePath);
                            if (context.mounted) {
                              context.read<AccountProvider>().updateAccount(user);
                              _showFeedback(context, 'Profile picture updated! 📸');
                            }
                          }
                        } catch (e) {
                          debugPrint('Error picking profile image: $e');
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black26,
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          color: Colors.white,
                          size: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                user.name,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: user.id,
                  isDense: true,
                  dropdownColor: Colors.white,
                  icon: const Icon(Icons.keyboard_arrow_down, color: AppColors.textSecondary, size: 16),
                  style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.bold),
                  onChanged: (String? newValue) {
                    if (newValue != null && newValue != user.id) {
                      context.read<AccountProvider>().switchAccount(newValue);
                    }
                  },
                  items: () {
                    final rawList = context.watch<AccountProvider>().accounts;
                    final Map<String, UserAccount> uniqueMap = {};
                    for (var acc in rawList) {
                      final key = acc.email.trim().toLowerCase();
                      if (key.isNotEmpty && (!uniqueMap.containsKey(key) || acc.id == user.id)) {
                        uniqueMap[key] = acc;
                      }
                    }
                    return uniqueMap.values.map((UserAccount account) {
                      return DropdownMenuItem<String>(
                        value: account.id,
                        child: Text(
                          account.email,
                          style: const TextStyle(color: AppColors.textPrimary),
                        ),
                      );
                    }).toList();
                  }(),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () {
                    final activeAcc = context.read<AccountProvider>().selectedAccount;
                    Navigator.pop(context);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ManageAccountScreen(
                          accountEmail: activeAcc?.email,
                        ),
                      ),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(color: AppColors.primary.withValues(alpha: 0.2)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Manage your Account', style: AppTextStyles.button),
                ),
              ),
              const SizedBox(height: 24),
              Divider(color: AppColors.darkShadow.withValues(alpha: 0.5)),
              const SizedBox(height: 12),
              
              // Add another account option
              InkWell(
                onTap: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  );
                },
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.add, size: 20, color: AppColors.textPrimary),
                      const SizedBox(width: 12),
                      Text('Add another account', style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
              ),

              // Sign out of this account
              InkWell(
                onTap: () {
                  Navigator.pop(context);
                  _performSignOutCurrent(context);
                },
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.person_remove_outlined, size: 20, color: AppColors.textPrimary),
                      const SizedBox(width: 12),
                      Text('Sign out of this account', style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
              ),

              // Sign out of all accounts option
              InkWell(
                onTap: () {
                  Navigator.pop(context);
                  _performSignOut(context);
                },
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.logout, size: 20, color: AppColors.textPrimary),
                      const SizedBox(width: 12),
                      Text('Sign out of all accounts', style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
              ),
              
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      LegalDocumentsPage.openPrivacyPolicy(context);
                    },
                    child: Text(
                      'Privacy Policy',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      '•',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      LegalDocumentsPage.openTermsAndConditions(context);
                    },
                    child: Text(
                      'Terms of Service',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
