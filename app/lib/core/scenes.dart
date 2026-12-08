// Which picture of Yura shows, and what she is wearing.
// Her clothes follow what she is doing, never chance:
//   home and kitchen → cream sweater (apron only in the kitchen)
//   work at the desk  → blue cardigan
//   11 pm to 7 am     → pajamas
//   special days      → kira
import 'dart:math';

class YuraPic {
  final String id;
  final double w, h;
  final String group; // home, cook, work, night, kira
  final bool mouth; // has a talking mouth (the close-up)
  const YuraPic(this.id, this.w, this.h, this.group, {this.mouth = false});
  String get asset => 'assets/yura/$id.webp';
  String get cut => 'assets/yura/${id}_cut.webp';
}

const yuraPics = <String, YuraPic>{
  'home_standing': YuraPic('home_standing', 941, 1672, 'home'),
  'home_typing': YuraPic('home_typing', 941, 1672, 'home'),
  'home_noodles': YuraPic('home_noodles', 1080, 831, 'home'),
  'home_closeup_talk': YuraPic('home_closeup_talk', 1080, 1013, 'home', mouth: true),
  'cook_stirring': YuraPic('cook_stirring', 1072, 2080, 'cook'),
  'cook_chopping': YuraPic('cook_chopping', 912, 2080, 'cook'),
  'cook_tasting': YuraPic('cook_tasting', 932, 2080, 'cook'),
  'cook_serving': YuraPic('cook_serving', 944, 2080, 'cook'),
  'cook_oops': YuraPic('cook_oops', 936, 2080, 'cook'),
  'work_typing': YuraPic('work_typing', 1080, 1668, 'work'),
  'work_writing': YuraPic('work_writing', 912, 1680, 'work'),
  'work_thinking': YuraPic('work_thinking', 932, 1680, 'work'),
  'work_tired': YuraPic('work_tired', 928, 1680, 'work'),
  'work_cheer': YuraPic('work_cheer', 932, 1680, 'work'),
  'night_sleeping': YuraPic('night_sleeping', 1080, 1922, 'night'),
  'night_waking': YuraPic('night_waking', 1080, 1922, 'night'),
  'special_kira': YuraPic('special_kira', 1080, 1922, 'kira'),
};

/// Where her mouth is on the close-up (in its own pixels), for the talking mouth.
const mouthBox = (x: 500.4, y: 421.2, w: 150.0, h: 100.0);

/// What she's busy with right now (set by her brain or the app).
/// '' (her normal day), cooking, news, cheer, work.
class Activity {
  String kind = '';
  int step = 0; // cooking step
  DateTime until = DateTime(2000);
  bool get on => kind.isNotEmpty && DateTime.now().isBefore(until);
}

/// Her normal day when nothing special is happening.
String dayScene(DateTime now) {
  final h = now.hour, half = (now.minute ~/ 30) + h * 2;
  if (h >= 22 || h < 7) return 'work_tired'; // up late (asleep is handled separately)
  if (h < 9) return 'home_standing';
  if (h < 12) return half.isEven ? 'work_typing' : 'work_writing';
  if (h < 14) return 'home_noodles';
  if (h < 17) return const ['work_thinking', 'work_typing', 'work_writing'][half % 3];
  if (h < 19) return half.isEven ? 'home_standing' : 'home_typing';
  if (h < 21) return const ['cook_stirring', 'cook_chopping', 'cook_tasting'][(now.minute ~/ 20) % 3]; // cooking dinner
  return 'work_tired';
}

String chooseScene({
  required DateTime now,
  required bool sleeping,
  required bool pajamas,
  required bool kira,
  required bool speaking,
  required String mode,
  required Activity activity,
}) {
  if (sleeping) return 'night_sleeping';
  if (pajamas) return 'night_waking';
  if (kira) return 'special_kira';
  String idle;
  if (activity.on) {
    idle = switch (activity.kind) {
      'cooking' => const ['cook_chopping', 'cook_stirring', 'cook_tasting', 'cook_stirring', 'cook_serving'][min(4, max(0, activity.step - 1))],
      'oops' => 'cook_oops',
      'serve' => 'cook_serving',
      'news' => 'home_typing',
      'cheer' => 'work_cheer',
      'work' => 'work_typing',
      _ => dayScene(now),
    };
  } else if (mode == 'business' || mode == 'teacher') {
    idle = 'work_typing';
  } else {
    idle = dayScene(now);
  }
  // Talking: at home she leans in close and you see her lips move. At the desk
  // (blue cardigan) she stays where she is, so her clothes never jump.
  if (speaking && yuraPics[idle]!.group == 'home') return 'home_closeup_talk';
  return idle;
}

/// What she's wearing, for her brain.
String outfitText(String scene) => switch (yuraPics[scene]?.group) {
      'cook' => 'your cream cable-knit sweater with a light-blue apron (you are in the kitchen)',
      'work' => 'your white blouse and light-blue cardigan (work clothes, at your desk)',
      'night' => 'your light-blue pajamas',
      'kira' => 'your kira (Bhutanese national dress)',
      _ => 'your cream cable-knit sweater and long navy skirt',
    };

/// Light of the day on her room: morning, noon, evening, night.
String lightOf(DateTime now) {
  final h = now.hour;
  if (h >= 5 && h < 10) return 'morning';
  if (h < 17 && h >= 10) return 'noon';
  if (h >= 17 && h < 19) return 'evening';
  return 'night';
}

/// Dark mode: always, never, or from 7 pm to 7 am.
bool darkFor(String theme, DateTime now) => theme == 'dark' || (theme != 'light' && (now.hour >= 19 || now.hour < 7));

/* ---------- Tiny Yura's clothes ---------- */
/// Which outfit set tiny Yura wears: kira, night (pajamas), or the season.
String tinyOutfit({required DateTime now, required bool kira, required String season}) {
  if (kira) return 'kira';
  if (now.hour >= 22 || now.hour < 7) return 'night';
  return season;
}
