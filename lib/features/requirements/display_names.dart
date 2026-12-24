import '../../ui/sg_l10n.dart';

// Display-only names for values the server sends as codes. The wire value is
// never changed: forms keep sending the code, they just show this.

/// "standard" -> "Standard", "xl" -> "XL", "premium_suv" -> "Premium SUV".
/// `hatchback` is "Mini", exactly as the rider app calls it (round 13).
String vehicleClassName(String code) {
  if (const {'hatchback', 'mini'}.contains(code.trim().toLowerCase())) {
    return 'Mini';
  }
  const upper = {'xl', 'suv', 'ev'};
  final words = code
      .trim()
      .split(RegExp(r'[\s_\-]+'))
      .where((w) => w.isNotEmpty)
      .map((w) {
        final lower = w.toLowerCase();
        if (upper.contains(lower)) return lower.toUpperCase();
        return lower[0].toUpperCase() + lower.substring(1);
      });
  return words.join(' ');
}

/// The class as the rider app names it, in the driver's language. Offer and
/// trip cards use this so the two apps cannot call one class two things.
String? vehicleClassLabel(String? code) {
  final c = code?.trim();
  if (c == null || c.isEmpty) return null;
  final l = sgStrings();
  return switch (c.toLowerCase()) {
    'auto' => l.classAuto,
    'mini' || 'hatchback' => l.classMini,
    'sedan' => l.classSedan,
    'suv' => l.classSuv,
    'bike' => l.classBike,
    _ => vehicleClassName(c),
  };
}

/// A colour name as shown: US English spells "Grey" as "Gray". The stored and
/// sent value stays whatever the catalogue says.
String colourLabel(String name, {required bool us}) {
  if (!us) return name;
  return name.replaceAllMapped(
    RegExp(r'grey', caseSensitive: false),
    (m) => m[0] == 'GREY' ? 'GRAY' : (m[0]![0] == 'G' ? 'Gray' : 'gray'),
  );
}
