import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../home/ui/home_screen.dart';
import '../domain/auth_notifier.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/network/image_service.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    return Scaffold(
      backgroundColor: AppTheme.darkBackground,
      appBar: AppBar(
        title: const Text('Account Information'),
        backgroundColor: AppTheme.primaryDark,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/settings'),
        ),
      ),
      body: authState.when(
        initial: () => const Center(child: CircularProgressIndicator()),
        loading: () => const Center(child: CircularProgressIndicator()),
        authenticated: (user) {
          if (user == null) {
            return const Center(
              child: Text(
                'No user data available',
                style: TextStyle(color: Colors.white),
              ),
            );
          }
          return _buildAccountContent(context, user);
        },
        error: (message) => Center(
          child: Text(
            'Error: $message',
            style: const TextStyle(color: Colors.red),
          ),
        ),
        unauthenticated: () => const Center(
          child: Text(
            'Please log in to view account information',
            style: TextStyle(color: Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _buildAccountContent(BuildContext context, user) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Profile Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: AppTheme.yellowToDarkYellowGradient,
              boxShadow: [
                BoxShadow(
                  color: AppTheme.accentYellow.withOpacity(0.3),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              children: [
                // Profile Picture
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withOpacity(0.4),
                      width: 4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.2),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: CircleAvatar(
                    radius: 50,
                    backgroundColor: Colors.white.withOpacity(0.1),
                    child: Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppTheme.accentYellow.withOpacity(0.8),
                            AppTheme.accentDarkYellow.withOpacity(0.8),
                          ],
                        ),
                        shape: BoxShape.circle,
                      ),
                      // child: Stack(
                      //   children: [
                      //     // Default avatar icon (always visible)
                      //     const Center(
                      //       child: Icon(
                      //         Icons.person,
                      //         size: 50,
                      //         color: Colors.white,
                      //       ),
                      //     ),
                      //     // Try to load actual avatar image (overlay if successful)
                      //     if (user.avatarUrl != null)
                      //       ClipOval(
                      //         child: CachedNetworkImage(
                      //           imageUrl: ImageService.getWorkingProxyUrl(user.avatarUrl!),
                      //           width: 100,
                      //           height: 100,
                      //           fit: BoxFit.cover,
                      //           httpHeaders: {
                      //             'User-Agent': 'OZ-Vault-App/1.0',
                      //           },
                      //           placeholder: (context, url) => const SizedBox.shrink(),
                      //           errorWidget: (context, url, error) => const SizedBox.shrink(),
                      //         ),
                      //       ),
                      //   ],
                      // ),
                      child: ClipOval(
                        child: user.avatarUrl != null && user.avatarUrl!.isNotEmpty
                            ? CachedNetworkImage(
                          imageUrl: ImageService.getWorkingProxyUrl(user.avatarUrl!),
                          width: 100,
                          height: 100,
                          fit: BoxFit.cover,
                          httpHeaders: const {
                            'User-Agent': 'OZ-Vault-App/1.0',
                          },
                          placeholder: (context, url) => Container(
                            color: Colors.grey.shade800,
                            child: const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                          errorWidget: (context, url, error) => const Center(
                            child: Icon(
                              Icons.person,
                              size: 50,
                              color: Colors.white,
                            ),
                          ),
                        )
                            : Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                AppTheme.accentYellow.withOpacity(0.8),
                                AppTheme.accentDarkYellow.withOpacity(0.8),
                              ],
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.person,
                              size: 50,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  getUsername(user.username),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  user.email,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.8),
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),

          // Account Details Section
          Text(
            'Account Details',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),

          // Account Information Cards
          _buildInfoCard(
            context,
            'Personal Information',
            [
              _buildInfoRow('Full Name', user.name),
              _buildInfoRow('Username', getUsername(user.username)),
              _buildInfoRow('Email Address', user.email),
            ],
            Icons.person_outline,
            AppTheme.accentYellow,
          ),
          const SizedBox(height: 16),

          _buildInfoCard(
            context,
            'Wallet Information',
            [
              _buildInfoRow('Current Balance', '\$${user.walletAmount.toStringAsFixed(2)}'),
              _buildInfoRow('Currency', 'USD'),
              _buildInfoRow('Status', 'Active'),
            ],
            Icons.account_balance_wallet_outlined,
            AppTheme.accentBlue,
          ),
          const SizedBox(height: 16),

          _buildInfoCard(
            context,
            'Account Status',
            [
              _buildInfoRow('Account Type', 'Premium'),
              _buildInfoRow('Verification', 'Verified'),
              _buildInfoRow('Last Updated', _formatDate(DateTime.now())),
            ],
            Icons.verified_user_outlined,
            AppTheme.accentOrange,
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard(
    BuildContext context,
    String title,
    List<Widget> children,
    IconData icon,
    Color accentColor,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accentColor.withOpacity(0.2),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color: accentColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: TextStyle(
                color: Colors.white.withOpacity(0.7),
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }
}
