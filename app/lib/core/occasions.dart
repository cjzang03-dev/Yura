// Special days in Bhutan, when Yura wears her kira.
// Fixed-date national days only; days that move with the lunar calendar
// (Losar, Tshechus, Blessed Rainy Day…) Hiro can ask for: "wear your kira".

const _fixed = {
  '01-02': 'Nyilo (winter solstice)',
  '02-21': "His Majesty the King's birthday",
  '02-22': "His Majesty the King's birthday",
  '02-23': "His Majesty the King's birthday",
  '05-02': 'Birth anniversary of the Third King',
  '11-01': 'Coronation Day of the Fifth King',
  '11-11': 'Birth anniversary of the Fourth King (Constitution Day)',
  '12-17': 'National Day',
};

/// Today's special day, or null.
String? occasionOn(DateTime d) => _fixed['${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}'];

/// outfit: "auto" (kira on special days), "kira" (always), "usual" (never).
bool wearsKira(String outfit, DateTime d) => outfit == 'kira' || (outfit == 'auto' && occasionOn(d) != null);
