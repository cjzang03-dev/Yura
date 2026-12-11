// Special days in Bhutan, when Yura wears her kira.
// Fixed-date national days, plus the lunar days we know the dates of
// (Losar, Thimphu Tshechu): add each new year's dates to [_lunar].
// Hiro can always ask: "wear your kira".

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

/// Days that move with the lunar calendar (published dates; check each year).
const _lunar = {
  '2026-02-18': 'Losar (New Year)',
  '2026-02-19': 'Losar (New Year)',
  '2026-09-21': 'Thimphu Tshechu',
  '2026-09-22': 'Thimphu Tshechu',
  '2026-09-23': 'Thimphu Tshechu and Blessed Rainy Day',
  '2027-02-07': 'Losar (New Year)',
  '2027-02-08': 'Losar (New Year)',
  '2027-10-11': 'Thimphu Tshechu',
  '2027-10-12': 'Thimphu Tshechu',
};

/// Dates she looked up herself on the web (Losar, Tshechu, Dashain… move every
/// year with the lunar calendar). "YYYY-MM-DD" → name. Filled by the app.
final Map<String, String> learnedDays = {};

/// Read her web answer: lines like "2028-01-27 | Losar". Only that year's
/// lunar festivals are kept.
Map<String, String> parseFestivalDates(String reply, int year) {
  final out = <String, String>{};
  final re = RegExp(r'(\d{4})-(\d{2})-(\d{2})\s*[|:–-]+\s*([^\n|]{3,60})');
  for (final m in re.allMatches(reply)) {
    if (int.parse(m[1]!) != year) continue;
    final month = int.parse(m[2]!), day = int.parse(m[3]!);
    if (month < 1 || month > 12 || day < 1 || day > 31) continue;
    final name = m[4]!.replaceAll(RegExp(r'[*_`]'), '').trim();
    final n = name.toLowerCase();
    final kept = n.contains('losar')
        ? 'Losar (New Year)'
        : n.contains('rainy')
        ? 'Blessed Rainy Day'
        : n.contains('tshechu') || n.contains('tsechu')
        ? 'Thimphu Tshechu'
        : n.contains('dashain') || n.contains('dussehra')
        ? 'Dashain'
        : null;
    if (kept != null) out['${m[1]}-${m[2]}-${m[3]}'] = kept;
  }
  return out;
}

/// Festivals that bring decorations but not the kira.
const _dashain = {'2026-10-21', '2027-10-10'};

String _md(DateTime d) => '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String _ymd(DateTime d) => '${d.year}-${_md(d)}';

/// Today's special day in Bhutan (she wears her kira), or null.
String? occasionOn(DateTime d) {
  final learned = learnedDays[_ymd(d)];
  return _fixed[_md(d)] ?? _lunar[_ymd(d)] ?? (learned != null && learned != 'Dashain' ? learned : null);
}

/// Today's decorations: what kind, and what day it is. [birthday] is Hiro's ("MM-DD").
({String kind, String name})? festiveOn(DateTime d, {String birthday = ''}) {
  final md = _md(d);
  if (birthday.isNotEmpty && md == birthday) return (kind: 'birthday', name: "Hiro's birthday");
  if (md == '01-01') return (kind: 'birthday', name: "New Year's Day, and Yura's own birthday");
  if (md == '12-31') return (kind: 'newyear', name: "New Year's Eve");
  if (md == '12-24') return (kind: 'christmas', name: 'Christmas Eve');
  if (md == '12-25') return (kind: 'christmas', name: 'Christmas');
  if (md == '12-23' || md == '12-26') return (kind: 'christmas', name: '');
  if (_dashain.contains(_ymd(d)) || learnedDays[_ymd(d)] == 'Dashain') return (kind: 'dashain', name: 'Dashain');
  final lunar = _lunar[_ymd(d)] ?? learnedDays[_ymd(d)];
  if (lunar != null) return (kind: lunar.startsWith('Losar') ? 'losar' : 'tshechu', name: lunar);
  if (md == '01-02') return (kind: 'losar', name: _fixed[md]!);
  final day = _fixed[md];
  if (day != null) return (kind: 'bhutan', name: day);
  return null;
}

/// Fireworks in her window: New Year's Eve from 8 pm until 1 am.
bool fireworksAt(DateTime d) => (d.month == 12 && d.day == 31 && d.hour >= 20) || (d.month == 1 && d.day == 1 && d.hour < 1);

/// outfit: "auto" (kira on special days), "kira" (always), "usual" (never).
bool wearsKira(String outfit, DateTime d) => outfit == 'kira' || (outfit == 'auto' && occasionOn(d) != null);
