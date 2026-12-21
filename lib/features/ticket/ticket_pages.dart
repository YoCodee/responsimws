import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/utils/copy_text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/bina_muda_loc.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_helper.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/shimmer_skeleton.dart';
import '../../core/widgets/status_badge.dart';
import 'ticket_data.dart';
import 'ticket_surface.dart';

class _TicketScaffold extends ConsumerWidget {
  const _TicketScaffold({
    required this.userId,
    required this.title,
    required this.onBack,
    required this.content,
    this.action,
    this.embedded = false,
  });
  final String userId, title;
  final VoidCallback onBack;
  final Widget? action;
  final Widget Function(List<Ticket>) content;
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = ticketsProvider(userId);
    final data = ref.watch(provider);
    final scaffold = Scaffold(
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        leading: embedded ? null : BackButton(onPressed: onBack),
        automaticallyImplyLeading: !embedded,
        title: Text(title),
        actions: [if (action != null) action!],
      ),
      body: SafeArea(
        bottom: !embedded,
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(provider);
            try {
              await ref.read(provider.future);
            } catch (_) {
              /* Error state below. */
            }
          },
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: data.when(
                loading: () => ListView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    12,
                    16,
                    embedded ? AppTheme.navClearance : 24,
                  ),
                  children: const [
                    SkeletonCard(lines: 2),
                    SizedBox(height: 12),
                    SkeletonCard(lines: 2),
                    SizedBox(height: 12),
                    SkeletonCard(lines: 2),
                  ],
                ),
                error: (_, _) => Center(
                  child: TextButton.icon(
                    onPressed: () => ref.invalidate(provider),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Muat ulang tiket'),
                  ),
                ),
                data: content,
              ),
            ),
          ),
        ),
      ),
    );
    if (embedded) return scaffold;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) onBack();
      },
      child: scaffold,
    );
  }
}

class TicketHistory extends StatelessWidget {
  const TicketHistory({
    super.key,
    required this.userId,
    required this.onBack,
    required this.onOpen,
    this.embedded = false,
  });
  final String userId;
  final VoidCallback onBack;
  final ValueChanged<String> onOpen;
  final bool embedded;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _TicketScaffold(
      userId: userId,
      title: embedded ? 'Tiketku' : 'Riwayat booking',
      onBack: onBack,
      embedded: embedded,
      content: (tickets) {
        if (tickets.isEmpty) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              32,
              32,
              32,
              embedded ? AppTheme.navClearance : 32,
            ),
            children: [
              const SizedBox(height: 80),
              const Icon(
                Icons.confirmation_number_outlined,
                size: 56,
                color: AppTheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'Belum ada booking',
                style: text.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Center(
                child: FilledButton(
                  onPressed: onBack,
                  child: const Text('Pilih jadwal'),
                ),
              ),
            ],
          );
        }
        return ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            embedded ? AppTheme.navClearance : 24,
          ),
          itemCount: tickets.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final t = tickets[index];
            return Material(
              color: AppTheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: !t.finished
                      ? AppTheme.primary.withValues(alpha: .35)
                      : AppTheme.border,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onOpen(t.id);
                },
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(t.court, style: text.titleLarge),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: AppTheme.textSecondary,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        t.day,
                        style: text.bodyMedium?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      Text(
                        t.time,
                        style: text.titleMedium?.copyWith(
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusBadge(label: t.label, tone: t.tone),
                          if (!t.finished)
                            Text(
                              'Sisa ${formatRupiah(t.balance)}',
                              style: text.bodyMedium?.copyWith(
                                color: AppTheme.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class TicketPage extends StatelessWidget {
  const TicketPage({
    super.key,
    required this.userId,
    required this.bookingId,
    required this.onBack,
    this.onHistory,
    this.initialPlayers,
  });
  final String userId, bookingId;
  final int? initialPlayers;
  final VoidCallback onBack;
  final VoidCallback? onHistory;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _TicketScaffold(
      userId: userId,
      title: 'E-Ticket',
      onBack: onBack,
      action: onHistory == null
          ? null
          : TextButton.icon(
              onPressed: onHistory,
              icon: const Icon(Icons.history),
              label: const Text('Riwayat'),
            ),
      content: (tickets) {
        final ticket = tickets.where((t) => t.id == bookingId).firstOrNull;
        if (ticket == null)
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(32),
            children: [
              const Text(
                'Tiket belum tersedia. Tarik ke bawah untuk memuat ulang.',
              ),
              if (onHistory != null)
                TextButton(
                  onPressed: onHistory,
                  child: const Text('Lihat riwayat'),
                ),
            ],
          );
        final nowWib = DateTime.now().toUtc().add(const Duration(hours: 7));
        final countdown = ticket.countdownLabel(nowWib);
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          children: [
            TicketSurface(
              header: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.sports_basketball_rounded,
                        color: AppTheme.white,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'BinaMuda Hoops',
                          style: text.titleMedium?.copyWith(
                            color: AppTheme.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    ticket.court.replaceFirst('Bina Muda ', ''),
                    style: text.headlineLarge?.copyWith(
                      color: AppTheme.white,
                      height: 1.08,
                    ),
                  ),
                ],
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(ticket.day, style: text.bodyLarge),
                  Text(ticket.time, style: text.headlineSmall),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Semantics(
                        liveRegion: true,
                        child: StatusBadge(
                          label: ticket.label,
                          tone: ticket.tone,
                        ),
                      ),
                      if (countdown != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.accentSurface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppTheme.primary.withValues(alpha: .35),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.timer_outlined,
                                size: 15,
                                color: AppTheme.primary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                countdown,
                                style: text.labelMedium?.copyWith(
                                  color: AppTheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const Divider(height: 28),
                  Wrap(
                    spacing: 24,
                    runSpacing: 12,
                    children: [
                      _Amount('Total sewa', ticket.total),
                      if (!ticket.cancelled)
                        _Amount('Sisa bayar', ticket.balance, accent: true),
                    ],
                  ),
                ],
              ),
              stub: ticket.finished
                  ? Text(
                      ticket.cancelled ? 'Tiket dibatalkan' : 'Sesi selesai',
                      textAlign: TextAlign.center,
                      style: text.titleMedium,
                    )
                  : _Qr(code: ticket.code),
            ),
            if (!ticket.cancelled) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppTheme.surface,
                  foregroundColor: AppTheme.textPrimary,
                  minimumSize: const Size(double.infinity, 48),
                  side: const BorderSide(color: AppTheme.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => copyText(
                  context,
                  BinaMudaLoc.mapsUrl,
                  'Tautan Google Maps GOR Bina Muda disalin',
                ),
                icon: const Icon(
                  Icons.location_on_outlined,
                  size: 18,
                  color: AppTheme.primary,
                ),
                label: const Text('Salin Lokasi GOR Bina Muda (Maps)'),
              ),
              _Share(
                ticket: ticket,
                initialPlayers: initialPlayers,
                key: ValueKey(ticket.id),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _Amount extends StatelessWidget {
  const _Amount(this.title, this.value, {this.accent = false});
  final String title;
  final int value;
  final bool accent;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          formatRupiah(value),
          style: theme.textTheme.titleLarge?.copyWith(
            color: accent ? AppTheme.primary : null,
          ),
        ),
      ],
    );
  }
}

class _Qr extends ConsumerWidget {
  const _Qr({required this.code});
  final String code;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = ticketQrProvider(code);
    final qr = ref.watch(provider);
    final retry = TextButton.icon(
      onPressed: () => ref.invalidate(provider),
      icon: const Icon(Icons.refresh),
      label: const Text('Muat ulang QR'),
    );
    final image = qr.asData?.value;
    return Column(
      children: [
        if (qr.isLoading)
          const SizedBox(
            height: 188,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (image == null)
          retry
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppTheme.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Image.memory(
                image,
                width: 160,
                height: 160,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.none,
                semanticLabel: 'QR check-in',
                errorBuilder: (_, _, _) => retry,
              ),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          code,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelMedium,
        ),
        TextButton.icon(
          icon: const Icon(Icons.copy_outlined, size: 18),
          label: const Text('Salin kode'),
          onPressed: () => copyText(context, code, 'Kode booking disalin'),
        ),
      ],
    );
  }
}

class _Share extends ConsumerStatefulWidget {
  const _Share({super.key, required this.ticket, this.initialPlayers});
  final Ticket ticket;
  final int? initialPlayers;
  @override
  ConsumerState<_Share> createState() => _ShareState();
}

class _ShareState extends ConsumerState<_Share> {
  int? selected;
  @override
  Widget build(BuildContext context) {
    final t = widget.ticket;
    final text = Theme.of(context).textTheme;
    final players =
        selected ??
        widget.initialPlayers ??
        ref.watch(playerCountProvider(t.id)).asData?.value;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: GlassCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.groups_rounded,
                  size: 18,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Bagikan info patungan', style: text.titleMedium),
                ),
                DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: players,
                    dropdownColor: AppTheme.surfaceElevated,
                    hint: const Text('Pemain'),
                    items: [
                      for (int i = 5; i <= 15; i++)
                        DropdownMenuItem(value: i, child: Text('$i pemain')),
                    ],
                    onChanged: (count) {
                      if (count == null) return;
                      HapticFeedback.selectionClick();
                      setState(() => selected = count);
                      unawaited(rememberPlayers(t.id, count));
                    },
                  ),
                ),
              ],
            ),
            if (players != null) ...[
              const SizedBox(height: 6),
              AnimatedSwitcher(
                duration: reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                child: Align(
                  key: ValueKey(players),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatPatungan(t.total, players),
                    style: text.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Salin patungan untuk WhatsApp'),
              onPressed: players == null
                  ? null
                  : () {
                      final split = formatPatungan(t.total, players);
                      copyText(
                        context,
                        'BinaMuda Hoops · ${t.court}\n${t.day} · ${t.time}\nTotal ${formatRupiah(t.total)} · $players pemain\n$split',
                        'Patungan disalin untuk WhatsApp',
                      );
                    },
            ),
          ],
        ),
      ),
    );
  }
}
