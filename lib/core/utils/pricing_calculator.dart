class Slot {
  Slot(this.start, this.end) {
    if (start < 7 || end > 22 || start >= end)
      throw ArgumentError('Jam main di luar 07.00–22.00 WIB');
  }
  final int start, end;
  int get hours => end - start;
  int get lightingHours => (end - 18).clamp(0, hours);
  bool overlaps(Slot other) => start < other.end && end > other.start;
}

class PricingCalculator {
  const PricingCalculator({
    required this.hourlyRate,
    required this.peakRate,
    required this.lightingFeePerHour,
  });
  final int hourlyRate, peakRate, lightingFeePerHour;

  Quote calculate({
    required Slot slot,
    required bool peak,
    required int players,
    int? deposit,
    Iterable<({int price, int qty})> addons = const [],
  }) {
    RangeError.checkValueInInterval(players, 5, 15, 'players');
    if ([hourlyRate, peakRate, lightingFeePerHour].any((v) => v < 0))
      throw ArgumentError('Tarif negatif');
    final lighting = slot.lightingHours * lightingFeePerHour;
    final rent = (peak ? peakRate : hourlyRate) * slot.hours;
    var extras = 0;
    for (final item in addons) {
      if (item.price < 0 || item.qty < 1)
        throw ArgumentError('Add-on tidak valid');
      extras += item.price * item.qty;
    }
    final total = rent + lighting + extras;
    final minimum = (total + 1) ~/ 2;
    final paid = deposit ?? minimum;
    RangeError.checkValueInInterval(paid, minimum, total, 'deposit');
    return Quote._(
      rent,
      lighting,
      extras,
      paid,
      List.unmodifiable(
        List.generate(
          players,
          (i) => total ~/ players + (i < total % players ? 1 : 0),
        ),
      ),
    );
  }
}

class Quote {
  const Quote._(
    this.rent,
    this.lighting,
    this.extras,
    this.deposit,
    this.shares,
  );
  final int rent, lighting, extras, deposit;
  final List<int> shares;
  int get total => rent + lighting + extras;
  int get minimumDeposit => (total + 1) ~/ 2;
  int get remaining => total - deposit;
}
