import 'package:binamuda_hoops/core/theme/app_theme.dart';
import 'package:binamuda_hoops/core/widgets/glass_card.dart';
import 'package:binamuda_hoops/core/widgets/primary_cta_button.dart';
import 'package:binamuda_hoops/core/widgets/status_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  testWidgets('Dark Hardwood loads offline and wraps enlarged labels', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.runAsync(() async {
      expect(AppTheme.dark.colorScheme.primary, const Color(0xFFFF5E1A));
      await GoogleFonts.pendingFonts();
    });
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in const [
      Size(320, 640),
      Size(375, 812),
      Size(812, 375),
      Size(768, 1024),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(2),
            ),
            child: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  GlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Court B',
                          style: AppTheme.dark.textTheme.headlineLarge,
                        ),
                        for (final tone in StatusTone.values)
                          StatusBadge(
                            label: 'Menunggu verifikasi DP',
                            tone: tone,
                          ),
                        PrimaryCTAButton(
                          label: 'Konfirmasi pemesanan',
                          onPressed: () {},
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('CTA blocks taps while loading or disabled and keeps its size', (
    tester,
  ) async {
    var taps = 0;
    Future<void> show({
      bool loading = false,
      bool disabled = false,
      bool reduce = false,
    }) => tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduce),
          child: Center(
            child: PrimaryCTAButton(
              label: 'Pesan sekarang',
              onPressed: disabled ? null : () => taps++,
              isLoading: loading,
            ),
          ),
        ),
      ),
    );
    await show();
    final button = find.byType(FilledButton);
    final size = tester.getSize(button);
    expect(size.height, greaterThanOrEqualTo(48));
    await tester.tap(button);
    expect(taps, 1);
    await show(loading: true);
    expect(tester.getSize(button), size);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(button);
    await show(loading: true, reduce: true);
    expect(find.byIcon(Icons.hourglass_top_rounded), findsOneWidget);
    await show(disabled: true);
    await tester.tap(button);
    expect(taps, 1);
  });
}
