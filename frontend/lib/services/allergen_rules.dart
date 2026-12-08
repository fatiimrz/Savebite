//Written by Nahyun
//Common allergen list. Allergens from AI or typed by hand use the same names,
//so "gluten" becomes the "Gluten" chip instead of a second copy.

const List<String> kCommonAllergens = [
  'Gluten', 'Dairy', 'Nuts', 'Eggs', 'Soy',
  'Shellfish', 'Fish', 'Sesame', 'Wheat',
];

String canonicalAllergen(String raw) {
  final text = raw.trim();
  for (final a in kCommonAllergens) {
    if (a.toLowerCase() == text.toLowerCase()) return a;
  }
  return text;
}

List<String> normalizeAllergens(Iterable<String> raw) {
  final result = <String>[];
  for (final r in raw) {
    final name = canonicalAllergen(r);
    if (name.isEmpty || name.toLowerCase().startsWith('none')) continue;
    if (!result.contains(name)) result.add(name);
  }
  return result;
}
