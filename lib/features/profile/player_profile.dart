import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass_card.dart';
import '../ticket/ticket_data.dart';

final _playerProfileProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>?, String>((ref, userId) async {
      final row = await Supabase.instance.client
          .from('profiles')
          .select('full_name,role')
          .eq('id', userId)
          .maybeSingle();
      return row;
    });

class PlayerProfile extends ConsumerWidget {
  const PlayerProfile({
    super.key,
    required this.userId,
    required this.onLogout,
    this.onOpenTickets,
    this.bottomPadding = AppTheme.navClearance,
  });

  final String userId;
  final Future<void> Function() onLogout;
  final VoidCallback? onOpenTickets;
  final double bottomPadding;

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'BM';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<void> _confirmLogout(BuildContext context) async {
    await HapticFeedback.lightImpact();
    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppTheme.border),
        ),
        title: const Text('Keluar dari akun?'),
        content: const Text(
          'Kamu perlu masuk kembali dengan email untuk memesan lapangan atau melihat tiket.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.danger,
              foregroundColor: AppTheme.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await onLogout();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final authUser = Supabase.instance.client.auth.currentUser;
    final profileAsync = ref.watch(_playerProfileProvider(userId));
    final ticketsAsync = ref.watch(ticketsProvider(userId));

    final profile = profileAsync.asData?.value;
    final metaName = authUser?.userMetadata?['full_name'] as String?;
    final displayName =
        (profile?['full_name'] as String?)?.trim().isNotEmpty == true
        ? (profile!['full_name'] as String).trim()
        : (metaName?.trim().isNotEmpty == true
              ? metaName!.trim()
              : 'Pemain BinaMuda');
    final email = authUser?.email ?? 'Akun terdaftar';

    final tickets = ticketsAsync.asData?.value ?? const <Ticket>[];
    final activeCount = tickets
        .where(
          (t) => ['pending_dp', 'dp_paid', 'checked_in'].contains(t.status),
        )
        .length;
    final completedCount = tickets.where((t) => t.status == 'completed').length;

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(_playerProfileProvider(userId));
                ref.invalidate(ticketsProvider(userId));
                await ref
                    .refresh(_playerProfileProvider(userId).future)
                    .then<void>((_) {}, onError: (_) {});
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(20, 12, 20, bottomPadding),
                children: [
                  GlassCard(
                    child: Row(
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: AppTheme.accentSurface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: AppTheme.primary.withValues(alpha: .55),
                              width: 1.5,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            _initials(displayName),
                            style: text.headlineSmall?.copyWith(
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                displayName,
                                style: text.titleLarge,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                email,
                                style: text.bodyMedium?.copyWith(
                                  color: AppTheme.textSecondary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.primary.withValues(
                                    alpha: .14,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AppTheme.primary.withValues(
                                      alpha: .35,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  'Member Pemain',
                                  style: text.labelMedium?.copyWith(
                                    color: AppTheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _StatTile(
                          label: 'Aktif',
                          value: '$activeCount',
                          icon: Icons.confirmation_number_rounded,
                          accent: true,
                          onTap: onOpenTickets,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _StatTile(
                          label: 'Selesai',
                          value: '$completedCount',
                          icon: Icons.sports_basketball_rounded,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _StatTile(
                          label: 'Total',
                          value: '${tickets.length}',
                          icon: Icons.history_rounded,
                          onTap: onOpenTickets,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  GlassCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Informasi Arena', style: text.titleMedium),
                        const SizedBox(height: 12),
                        const _InfoRow(
                          icon: Icons.location_on_outlined,
                          title: 'GOR Bina Muda',
                          subtitle: 'Pangkalpinang, Kepulauan Bangka Belitung',
                        ),
                        const Divider(height: 20),
                        const _InfoRow(
                          icon: Icons.schedule_rounded,
                          title: 'Jam operasional',
                          subtitle: 'Setiap hari · 07.00 – 22.00 WIB',
                        ),
                        const Divider(height: 20),
                        const _InfoRow(
                          icon: Icons.bolt_rounded,
                          title: 'Happy Hour & Lampu',
                          subtitle:
                              'Happy Hour 07.00–15.00 (hari kerja) · Lampu mulai 18.00 WIB',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmLogout(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.dangerText,
                        side: BorderSide(
                          color: AppTheme.danger.withValues(alpha: .5),
                        ),
                        backgroundColor: AppTheme.lockedSurface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Keluar dari akun'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    this.accent = false,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final bool accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: accent ? AppTheme.accentSurface : AppTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: accent
              ? AppTheme.primary.withValues(alpha: .45)
              : AppTheme.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 18,
                color: accent ? AppTheme.primary : AppTheme.textSecondary,
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: text.headlineSmall?.copyWith(
                  color: accent ? AppTheme.primary : AppTheme.textPrimary,
                ),
              ),
              Text(
                label,
                style: text.bodySmall?.copyWith(color: AppTheme.textSecondary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppTheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: text.titleSmall),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: text.bodySmall?.copyWith(color: AppTheme.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
