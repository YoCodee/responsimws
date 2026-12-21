import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/floating_nav_bar.dart';
import '../booking/smart_booking.dart';
import '../home/player_home.dart';
import '../profile/player_profile.dart';
import '../ticket/ticket_data.dart';
import '../ticket/ticket_pages.dart';

class UserShell extends ConsumerStatefulWidget {
  const UserShell({
    super.key,
    required this.userId,
    required this.onLogout,
  });

  final String userId;
  final Future<void> Function() onLogout;

  @override
  ConsumerState<UserShell> createState() => _UserShellState();
}

class _UserShellState extends ConsumerState<UserShell> {
  int _index = 0;
  String? _requestedCourtId;
  int _bookingRequestTick = 0;

  void _selectTab(int next) {
    if (_index == next) return;
    HapticFeedback.selectionClick();
    setState(() => _index = next);
  }

  void _openBookingForCourt(String courtId) {
    HapticFeedback.selectionClick();
    setState(() {
      _requestedCourtId = courtId;
      _bookingRequestTick++;
      _index = 1;
    });
  }

  void _openTicketDetail(String bookingId) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TicketPage(
          userId: widget.userId,
          bookingId: bookingId,
          onBack: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    final today = DateUtils.dateOnly(now);
    final tickets = ref.watch(ticketsProvider(widget.userId)).asData?.value;
    final activeTicketsCount = (tickets ?? const <Ticket>[])
        .where(
          (t) =>
              ['pending_dp', 'dp_paid', 'checked_in'].contains(t.status) &&
              (t.date.isAfter(today) || t.date == today && t.end > now.hour),
        )
        .length;

    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _index != 0) {
          _selectTab(0);
        }
      },
      child: Scaffold(
        extendBody: true,
        body: Stack(
          children: [
            IndexedStack(
              index: _index,
              children: [
                PlayerHome(
                  userId: widget.userId,
                  onLogout: widget.onLogout,
                  embedded: true,
                  onBookCourt: _openBookingForCourt,
                  onOpenTickets: () => _selectTab(2),
                ),
                SmartBooking(
                  userId: widget.userId,
                  onLogout: widget.onLogout,
                  initialCourt: _requestedCourtId,
                  courtRequestTick: _bookingRequestTick,
                  embedded: true,
                  onOpenTickets: () => _selectTab(2),
                ),
                TicketHistory(
                  userId: widget.userId,
                  embedded: true,
                  onBack: () => _selectTab(1),
                  onOpen: _openTicketDetail,
                ),
                PlayerProfile(
                  userId: widget.userId,
                  onLogout: widget.onLogout,
                  onOpenTickets: () => _selectTab(2),
                ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: FloatingNavBar(
                currentIndex: _index,
                onTap: _selectTab,
                items: [
                  const FloatingNavItem(
                    label: 'Beranda',
                    icon: Icons.home_outlined,
                    activeIcon: Icons.home_rounded,
                  ),
                  const FloatingNavItem(
                    label: 'Booking',
                    icon: Icons.calendar_month_outlined,
                    activeIcon: Icons.calendar_month_rounded,
                  ),
                  FloatingNavItem(
                    label: 'Tiketku',
                    icon: Icons.confirmation_number_outlined,
                    activeIcon: Icons.confirmation_number_rounded,
                    badgeCount: activeTicketsCount,
                    badgeSemanticsLabel: 'tiket aktif',
                  ),
                  const FloatingNavItem(
                    label: 'Profil',
                    icon: Icons.person_outline_rounded,
                    activeIcon: Icons.person_rounded,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
