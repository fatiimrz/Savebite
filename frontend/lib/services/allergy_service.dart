class AllergyService {
  AllergyService._();

  // The nine major food allergens used in the U.S.
  static const List<String> majorAllergens = [
    'Milk',
    'Eggs',
    'Fish',
    'Crustacean Shellfish',
    'Tree Nuts',
    'Peanuts',
    'Wheat',
    'Soybeans',
    'Sesame',
  ];

  // Common allergy suggestions for the autocomplete field.
  static const List<String> suggestions = [
    ...majorAllergens,
    'Dairy',
    'Gluten',
    'Almonds',
    'Cashews',
    'Walnuts',
    'Pecans',
    'Hazelnuts',
    'Shrimp',
    'Crab',
    'Lobster',
  ];

  // Groups related names together.
  // For example, Dairy and Milk belong to the same group.
  static const Map<String, List<String>> _synonyms = {
    'milk': [
      'milk',
      'dairy',
      'butter',
      'cheese',
      'cream',
      'whey',
      'casein',
      'ghee',
      'yogurt',
      'yoghurt',
    ],
    'eggs': ['egg', 'eggs', 'albumin', 'egg white', 'egg yolk'],
    'fish': [
      'fish',
      'salmon',
      'tuna',
      'cod',
      'tilapia',
      'anchovy',
      'sardine',
      'trout',
    ],
    'crustacean shellfish': [
      'crustacean',
      'shellfish',
      'shrimp',
      'prawn',
      'crab',
      'lobster',
      'crayfish',
      'crawfish',
    ],
    'tree nuts': [
      'tree nut',
      'almond',
      'cashew',
      'walnut',
      'pecan',
      'pistachio',
      'hazelnut',
      'macadamia',
      'brazil nut',
      'pine nut',
    ],
    'peanuts': ['peanut', 'peanuts', 'groundnut'],
    'wheat': ['wheat', 'wheat flour', 'semolina', 'durum', 'spelt'],
    'soybeans': [
      'soy',
      'soybean',
      'soybeans',
      'soya',
      'tofu',
      'tempeh',
      'edamame',
    ],
    'sesame': ['sesame', 'tahini', 'sesame oil', 'sesame seeds'],
  };

  // Makes allergy labels consistent.
  static String normalize(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  // Returns the standard group for a known allergen.
  // Custom allergies remain unchanged.
  static String canonicalize(String allergy) {
    final normalized = normalize(allergy);

    for (final entry in _synonyms.entries) {
      if (entry.key == normalized ||
          entry.value.any((item) => normalize(item) == normalized)) {
        return entry.key;
      }
    }

    return normalized;
  }

  // Checks whether a word or phrase appears as a complete term.
  // This avoids matching "egg" inside words like "eggplant".
  static bool _containsTerm(String text, String term) {
    final normalizedText = normalize(text);
    final normalizedTerm = normalize(term);

    if (normalizedText.isEmpty || normalizedTerm.isEmpty) {
      return false;
    }

    final pattern = RegExp(
      r'(^|[^a-z0-9])' + RegExp.escape(normalizedTerm) + r'([^a-z0-9]|$)',
    );

    return pattern.hasMatch(normalizedText);
  }

  // Finds customer allergies that match the listing information.
  // Checks both ingredients and the provider's allergen field.
  static List<String> findMatches({
    required List<String> customerAllergies,
    required String ingredients,
    required String allergens,
  }) {
    final matches = <String>{};

    for (final allergy in customerAllergies) {
      final group = canonicalize(allergy);
      final terms = _synonyms[group] ?? [allergy];

      final ingredientMatch = terms.any(
        (term) => _containsTerm(ingredients, term),
      );

      final allergenMatch = terms.any((term) => _containsTerm(allergens, term));

      if (ingredientMatch || allergenMatch) {
        matches.add(allergy);
      }
    }

    return matches.toList();
  }

  // Indicates whether the listing has any ingredient/allergen information.
  static bool hasFoodInformation({
    required String ingredients,
    required String allergens,
  }) {
    return ingredients.trim().isNotEmpty || allergens.trim().isNotEmpty;
  }
}
