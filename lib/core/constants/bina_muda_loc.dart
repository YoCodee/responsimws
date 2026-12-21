abstract final class BinaMudaLoc {
  static const latitude = -2.1316;
  static const longitude = 106.1169;
  static const zone = 'Asia/Jakarta';
  static const bankName = 'Bank Sumsel Babel';
  static const accountNumber = '140090012345';
  static const accountHolder = 'GOR Bina Muda Pangkalpinang';
  static const mapsUrl =
      'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude';
  static String dateKey(DateTime date) =>
      date.toIso8601String().split('T').first;
}
