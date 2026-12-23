/// Display-only names for values the server sends as codes. The wire value is
/// never changed: forms keep sending the code, they just show this.

/// "standard" -> "Standard", "xl" -> "XL", "premium_suv" -> "Premium SUV".
String vehicleClassName(String code) {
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

/// A colour name as shown: US English spells "Grey" as "Gray". The stored and
/// sent value stays whatever the catalogue says.
String colourLabel(String name, {required bool us}) {
  if (!us) return name;
  return name.replaceAllMapped(
    RegExp(r'grey', caseSensitive: false),
    (m) => m[0] == 'GREY' ? 'GRAY' : (m[0]![0] == 'G' ? 'Gray' : 'gray'),
  );
}
