//Written by Nahyun
//Dietary tags list and the rules so tags do not conflict.
//Vegan turns on Vegetarian and Dairy-Free. Turning off Vegetarian or Dairy-Free turns off Vegan.

const List<String> kDietaryTags = [
  'Vegetarian', 'Vegan', 'Gluten-Free', 'Dairy-Free', 'Nut-Free', 'Halal', 'Kosher',
];

Map<String, bool> emptyDietaryTags() {
  return {for (final t in kDietaryTags) t: false};
}

void setDietaryTag(Map<String, bool> tags, String tag, bool value) {
  tags[tag] = value;

  if (tag == 'Vegan' && value) {
    tags['Vegetarian'] = true;
    tags['Dairy-Free'] = true;
  }

  if ((tag == 'Vegetarian' || tag == 'Dairy-Free') && !value) {
    tags['Vegan'] = false;
  }
}
