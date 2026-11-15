import 'package:flutter/material.dart';
import 'package:sub_get/services/auth_service.dart';
import 'package:sub_get/theme.dart';

void showPremiumOptionsDrawer(BuildContext context, {AppUser? user}) {
  showGeneralDialog<void>(
    context: context,
    barrierLabel: 'Close menu',
    barrierDismissible: true,
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (context, animation, secondaryAnimation) {
      return Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: 0.80,
          heightFactor: 1,
          child: _PremiumOptionsDrawer(user: user),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      return SlideTransition(
        position: Tween<Offset>(begin: const Offset(-1, 0), end: Offset.zero)
            .animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
        child: child,
      );
    },
  );
}

class _PremiumOptionsDrawer extends StatelessWidget {
  const _PremiumOptionsDrawer({this.user});

  final AppUser? user;

  @override
  Widget build(BuildContext context) {
    final name = user?.name.trim().isNotEmpty == true
        ? user!.name
        : 'Social Booster Member';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'S';

    return Material(
      color: const Color(0xFFFDFDFF),
      child: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 22, 14, 18),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFFE5E7EB))),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: const Color(0xFF6334DF),
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF111827),
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          user?.email ?? 'Your Social Booster account',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close menu',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                children: [
                  _section('LEARN & EARN'),
                  _item(
                    context,
                    icon: Icons.monetization_on_rounded,
                    title: 'Earn Money',
                    color: const Color(0xFF10B981),
                    onTap: () => _openRoute(context, '/home'),
                  ),
                  _item(
                    context,
                    icon: Icons.menu_book_rounded,
                    title: 'Courses',
                    color: const Color(0xFF3B82F6),
                    onTap: () => _openRoute(context, '/courses'),
                  ),
                  if (user?.email.trim().toLowerCase() == 'admin@admin.com')
                    _item(
                      context,
                      icon: Icons.video_settings_rounded,
                      title: 'Manage Courses',
                      color: const Color(0xFF8B5CF6),
                      onTap: () => _openRoute(context, '/admin_courses'),
                    ),
                  const SizedBox(height: 12),
                  _section('ACCOUNT'),
                  // _item(
                  //   context,
                  //   icon: Icons.notifications_none_rounded,
                  //   title: 'Notifications',
                  //   color: const Color(0xFF7C3AED),
                  //   onTap: () => _openRoute(context, '/notifications'),
                  // ),
                  // _item(
                  //   context,
                  //   icon: Icons.settings_outlined,
                  //   title: 'Settings',
                  //   color: const Color(0xFF3B82F6),
                  //   onTap: () => _openRoute(context, '/settings'),
                  // ),
                  const SizedBox(height: 12),
                  _section('SUPPORT'),
                  _item(
                    context,
                    icon: Icons.ios_share_rounded,
                    title: 'Share App',
                    color: const Color(0xFF7C3AED),
                    onTap: () => _showMessage(
                      context,
                      'Sharing link copied to clipboard!',
                    ),
                  ),
                  // _item(
                  //   context,
                  //   icon: Icons.star_rounded,
                  //   title: 'Rate Us',
                  //   color: const Color(0xFFF59E0B),
                  //   onTap: () =>
                  //       _showMessage(context, 'Thank you for rating us!'),
                  // ),
                  _item(
                    context,
                    icon: Icons.support_agent_rounded,
                    title: 'Support & Help Desk',
                    color: const Color(0xFF10B981),
                    onTap: () => _openRoute(context, '/support'),
                  ),
                  const SizedBox(height: 12),
                  _section('APP SETTINGS'),
                  _item(
                    context,
                    icon: Icons.privacy_tip_rounded,
                    title: 'Privacy Policy',
                    color: const Color(0xFF7C3AED),
                    onTap: () => _openRoute(context, '/privacy_policy'),
                  ),
                  _item(
                    context,
                    icon: Icons.info_rounded,
                    title: 'About Us',
                    color: const Color(0xFFF59E0B),
                    onTap: () => _showAbout(context),
                  ),
                  const SizedBox(height: 16),
                  _verificationCard(context),
                  const SizedBox(height: 12),
                  _item(
                    context,
                    icon: Icons.logout_rounded,
                    title: 'Log Out',
                    color: const Color(0xFFEF4444),
                    onTap: () => _logout(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Text(
      title,
      style: const TextStyle(
        color: Color(0xFF94A3B8),
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.4,
      ),
    ),
  );

  Widget _item(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: color, size: 25),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: Color(0xFF111827),
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFF94A3B8),
              size: 23,
            ),
          ],
        ),
      ),
    );
  }

  Widget _verificationCard(BuildContext context) {
    final verified = user?.isVerified ?? false;
    final color = verified ? const Color(0xFF10B981) : const Color(0xFFF59E0B);
    return InkWell(
      onTap: () => _openRoute(context, '/verify_email'),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Icon(Icons.verified_user_rounded, color: color, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'User Verification',
                    style: TextStyle(
                      color: Color(0xFF111827),
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    verified ? 'Verified' : 'Verify your email',
                    style: TextStyle(color: color, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFF94A3B8),
              size: 26,
            ),
          ],
        ),
      ),
    );
  }

  void _openRoute(BuildContext context, String route) {
    final navigator = Navigator.of(context, rootNavigator: true);
    navigator.pop();
    navigator.pushNamed(route);
  }

  void _showMessage(BuildContext context, String message) {
    final navigator = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.of(context);
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppTheme.secondary),
    );
  }

  void _showAbout(BuildContext context) {
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('About Us'),
        content: const Text(
          'Social Booster helps you boost your social media accounts and earn rewards by completing simple microtasks.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    navigator.pop();
    navigator.push(route);
  }

  void _logout(BuildContext context) {
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log Out'),
        content: const Text(
          'Are you sure you want to logout from your account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              await AuthService().logout();
              if (context.mounted) {
                Navigator.pushReplacementNamed(context, '/login');
              }
            },
            child: const Text(
              'Log Out',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    navigator.pop();
    navigator.push(route);
  }
}
