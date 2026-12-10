// Which picture of Yura shows, and what she is wearing.
// Her clothes follow what she is doing, never chance:
//   all day          → cream cable-knit sweater and navy skirt
//   in the kitchen   → the same, with her light-blue apron
//   in bed           → white pajamas with blue flowers
//   special days     → kira
// When she talks she stays in what she was doing: at home she turns to you on
// the sofa (a soft fade), in the kitchen she leans in with her apron on, and at
// the desk, in bed or in kira she simply talks from there.
import 'dart:math';

class YuraPic {
  final String id;
  final double w, h;
  final String group; // home, cook, work, night, kira
  final bool mouth; // has a talking mouth (the kitchen close-up)
  final bool ownLight; // already drawn at night: no extra night tint
  const YuraPic(this.id, this.w, this.h, this.group, {this.mouth = false, this.ownLight = false});
  String get asset => 'assets/yura/$id.webp';
  String get cut => 'assets/yura/${id}_cut.webp';
}

const yuraPics = <String, YuraPic>{
  'home_standing': YuraPic('home_standing', 941, 1672, 'home'),
  'home_sofa': YuraPic('home_sofa', 941, 1672, 'home'),
  'home_talk': YuraPic('home_talk', 941, 1672, 'home'),
  'home_tea': YuraPic('home_tea', 941, 1671, 'home'),
  'home_noodles': YuraPic('home_noodles', 589, 1331, 'home'),
  'home_phone': YuraPic('home_phone', 583, 1331, 'home'),
  'home_music': YuraPic('home_music', 595, 1312, 'home'),
  'home_listen': YuraPic('home_listen', 595, 1312, 'home'),
  'home_door': YuraPic('home_door', 595, 1312, 'home'),
  'home_reading': YuraPic('home_reading', 595, 1312, 'home'),
  'cook_stirring': YuraPic('cook_stirring', 651, 1199, 'cook'),
  'cook_chopping': YuraPic('cook_chopping', 912, 2080, 'cook'),
  'cook_tasting': YuraPic('cook_tasting', 932, 2080, 'cook'),
  'cook_serving': YuraPic('cook_serving', 652, 1199, 'cook'),
  'cook_oops': YuraPic('cook_oops', 936, 2080, 'cook'),
  'cook_talk': YuraPic('cook_talk', 1080, 1013, 'cook', mouth: true),
  'work_typing': YuraPic('work_typing', 941, 1672, 'work'),
  'work_writing': YuraPic('work_writing', 941, 1672, 'work'),
  'work_thinking': YuraPic('work_thinking', 941, 1671, 'work'),
  'work_tired': YuraPic('work_tired', 941, 1671, 'work', ownLight: true),
  'work_cheer': YuraPic('work_cheer', 941, 1672, 'work'),
  'night_sleeping': YuraPic('night_sleeping', 652, 1199, 'night', ownLight: true),
  'night_waking': YuraPic('night_waking', 651, 1199, 'night', ownLight: true),
  'day_sleeping': YuraPic('day_sleeping', 651, 1199, 'night'),
  'day_waking': YuraPic('day_waking', 652, 1199, 'night'),
  'special_kira': YuraPic('special_kira', 1080, 1922, 'kira'),
};

/// Where her mouth is on the kitchen close-up (in its own pixels), for the talking mouth.
const mouthBox = (x: 500.4, y: 421.2, w: 150.0, h: 100.0);

/// What she's busy with right now (set by her brain or the app).
/// '' (her normal day), cooking, oops, serve, news, cheer, work, music, tea, read, welcome.
class Activity {
  String kind = '';
  int step = 0; // cooking step
  DateTime until = DateTime(2000);
  bool get on => kind.isNotEmpty && DateTime.now().isBefore(until);
}

bool _dark(DateTime now) => now.hour >= 18 || now.hour < 6;

/// Her normal day when nothing special is happening.
String dayScene(DateTime now) {
  final h = now.hour, half = (now.minute ~/ 30) + h * 2;
  final weekend = now.weekday == DateTime.saturday || now.weekday == DateTime.sunday;
  if (h >= 22 || h < 7) return 'work_tired'; // up late (asleep is handled separately)
  if (h < 9) return 'home_tea'; // morning tea
  if (h < 12) {
    if (weekend) return const ['home_reading', 'home_tea', 'home_phone'][half % 3];
    return half.isEven ? 'work_typing' : 'work_writing';
  }
  if (h < 14) return 'home_noodles';
  if (h < 17) {
    if (weekend) return const ['home_sofa', 'home_reading', 'home_music'][half % 3];
    return const ['work_thinking', 'work_typing', 'work_writing'][half % 3];
  }
  if (h < 19) return const ['home_reading', 'home_phone', 'home_tea', 'home_sofa'][half % 4];
  if (h < 21) return const ['cook_stirring', 'cook_chopping', 'cook_tasting'][(now.minute ~/ 20) % 3]; // cooking dinner
  return const ['home_phone', 'home_music', 'home_reading'][half % 3]; // winding down
}

String chooseScene({
  required DateTime now,
  required bool sleeping,
  required bool pajamas,
  required bool kira,
  required bool speaking,
  required String mode,
  required Activity activity,
  bool listening = false,
  bool thinking = false,
  bool missed = false,
}) {
  if (sleeping) return _dark(now) ? 'night_sleeping' : 'day_sleeping';
  if (pajamas) return _dark(now) ? 'night_waking' : 'day_waking';
  if (kira) return 'special_kira';
  String idle;
  if (activity.on) {
    idle = switch (activity.kind) {
      'cooking' => const ['cook_chopping', 'cook_stirring', 'cook_tasting', 'cook_stirring', 'cook_serving'][min(4, max(0, activity.step - 1))],
      'oops' => 'cook_oops',
      'serve' => 'cook_serving',
      'news' => 'home_phone',
      'cheer' => 'work_cheer',
      'work' => 'work_typing',
      'music' => 'home_music',
      'tea' => 'home_tea',
      'read' => 'home_reading',
      'welcome' => 'home_door',
      _ => dayScene(now),
    };
  } else if (mode == 'business' || mode == 'teacher') {
    idle = 'work_typing';
  } else {
    idle = dayScene(now);
  }
  final group = yuraPics[idle]!.group;
  // No signs on the screen: her pose shows what she's doing.
  //   didn't hear → "hm?" with a hand by her ear (kitchen: she looks up at you)
  //   listening   → hand by her ear (kitchen: she looks up at you)
  //   thinking    → pen to her lips (kitchen: tasting, eyes closed)
  //   answering   → she talks to you from where she is
  if (missed || listening) return group == 'cook' ? 'cook_talk' : 'home_listen';
  if (thinking) return group == 'cook' ? 'cook_tasting' : 'work_thinking';
  if (speaking) {
    if (group == 'home') return 'home_talk';
    if (group == 'cook') return 'cook_talk';
    return idle;
  }
  return idle;
}

/// What she's wearing, for her brain.
String outfitText(String scene) => switch (yuraPics[scene]?.group) {
      'cook' => 'your cream cable-knit sweater with a light-blue apron (you are in the kitchen)',
      'work' => 'your cream cable-knit sweater and navy skirt (at your desk)',
      'night' => 'your white pajamas with little blue flowers',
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

/// A short moving clip between two poses. The video was made from the two
/// pictures cut to 9:16 (centred across, [cy] down), so its first and last
/// frames sit exactly on those parts of the pictures.
class YuraClip {
  final String asset;
  final double cx, cy;
  const YuraClip(this.asset, {this.cx = 0.5, this.cy = 0.4});
}

/// Clips by "from>to". Sofa and sofa-talk are the same spot, so both lead
/// into the listening clip.
const yuraClips = {
  'home_sofa>home_listen': YuraClip('assets/yura/clips/sofa_listen.mp4'),
  'home_talk>home_listen': YuraClip('assets/yura/clips/sofa_listen.mp4'),
};
