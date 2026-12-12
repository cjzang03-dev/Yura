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
  'work_talk': YuraPic('work_talk', 928, 1671, 'work'),
  'work_listen': YuraPic('work_listen', 928, 1671, 'work'),
  // Home clothes (hoodie): evenings, early mornings and weekends.
  'hoodie_sofa': YuraPic('hoodie_sofa', 700, 1875, 'home'),
  'hoodie_listen': YuraPic('hoodie_listen', 700, 1863, 'home'),
  'hoodie_talk': YuraPic('hoodie_talk', 700, 1899, 'home'),
  'hoodie_think': YuraPic('hoodie_think', 700, 1877, 'home'),
  'hoodie_tea': YuraPic('hoodie_tea', 700, 1865, 'home'),
  'hoodie_read': YuraPic('hoodie_read', 700, 1902, 'home'),
  'hoodie_phone': YuraPic('hoodie_phone', 587, 1330, 'home'),
  'hoodie_music': YuraPic('hoodie_music', 584, 1330, 'home'),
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

/// Home clothes: before 9 am and from 5 pm on weekdays, all weekend (not in bed).
bool hoodieTime(DateTime t) => !bedtimeAt(t) && (t.weekday == DateTime.saturday || t.weekday == DateTime.sunday || t.hour < 9 || t.hour >= 17);

/// In her hoodie she stays on the sofa. Poses without a hoodie picture yet
/// (phone, music…) use one she has.
const _hoodieIdle = {
  'home_sofa': 'hoodie_sofa',
  'home_talk': 'hoodie_talk',
  'home_tea': 'hoodie_tea',
  'home_reading': 'hoodie_read',
  'home_phone': 'hoodie_phone',
  'home_music': 'hoodie_music',
  'home_noodles': 'hoodie_noodles',
  'home_standing': 'hoodie_sofa',
};

/// Her bedtime: 10:30 pm to 7 am.
bool bedtimeAt(DateTime t) => t.hour * 60 + t.minute >= 22 * 60 + 30 || t.hour < 7;

bool _dark(DateTime now) => now.hour >= 18 || now.hour < 6;

/// Her normal day when nothing special is happening.
String dayScene(DateTime now) {
  final h = now.hour, half = (now.minute ~/ 30) + h * 2;
  final weekend = now.weekday == DateTime.saturday || now.weekday == DateTime.sunday;
  if (bedtimeAt(now)) return 'work_tired'; // up late (asleep is handled separately)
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
  bool chatting = false,
  bool atDesk = false,
  bool hoodie = false,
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
  // A talk with Hiro, without jumping around the house:
  //   kitchen → she stays at the stove: looks up at you, tastes while she thinks
  //   anywhere else → she puts it down and comes to the sofa to listen
  //     (hand by her ear), then walks to her desk to think (pen to her lips,
  //     a moving clip joins the two) and answers from there, explaining
  //     with her hands (another clip).
  //     Quick answers that need no thinking: from the sofa, turned to you.
  // She goes back to what she was doing a little after the talk ends.
  // Welcoming him at the door: she says hello from the door.
  // Home clothes: the whole talk on the sofa (her desk is for work time).
  // (Work things she was asked to do, the kitchen and the door keep their own clothes.)
  final homeClothes = hoodie && mode != 'business' && mode != 'teacher' && group != 'cook' && idle != 'home_door' && !(activity.on && group == 'work');
  if (homeClothes) {
    if (missed || listening) return 'hoodie_listen';
    if (thinking) return 'hoodie_think';
    if (speaking || chatting) return 'hoodie_talk';
    final h = _hoodieIdle[idle];
    if (h != null && yuraPics.containsKey(h)) return h;
    // No hoodie picture for this yet: something she has, except when she's
    // busy with it on purpose (music playing → headphones, even in the sweater).
    return activity.on ? idle : const ['hoodie_sofa', 'hoodie_read', 'hoodie_tea'][(now.hour * 2 + now.minute ~/ 30) % 3];
  }
  if (group == 'cook') {
    if (missed || listening) return 'cook_talk';
    if (thinking) return 'cook_tasting';
    if (speaking || chatting) return 'cook_talk';
    return idle;
  }
  // Once at her desk, the rest of the talk stays there (listening with her pen by her ear).
  if (missed || listening) return atDesk ? 'work_listen' : 'home_listen';
  if (thinking) return 'work_thinking';
  if (idle == 'home_door') return idle;
  if (speaking || chatting) return atDesk ? 'work_talk' : 'home_talk';
  return idle;
}

/// What she's wearing, for her brain.
String outfitText(String scene) => scene.startsWith('hoodie')
    ? 'your oversized pastel-blue hoodie, black leggings and fluffy white socks (relaxing at home)'
    : switch (yuraPics[scene]?.group) {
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
  if (bedtimeAt(now)) return 'night';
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

/// A loop that plays while she talks in a pose. With [part] (left, top,
/// width, height as parts of the picture) the video covers only that piece of
/// the picture, exactly where it was cut from, with soft edges so it blends in.
/// Without it, the video is a full 9:16 cut of the picture.
class YuraLoop {
  final String asset;
  final List<double>? part;

  /// How much of the sides and of the bottom fades softly into the picture.
  final double side, bottom;
  const YuraLoop(this.asset, {this.part, this.side = 0.06, this.bottom = 0.14});
}

/// Loops that play while she talks in a pose (start and end on its picture).
const yuraLoops = {
  'work_talk': YuraLoop('assets/yura/clips/work_talk_loop.mp4'),
  // Made from the top of hoodie_talk (x 23, y 63, 651 wide of 700x1899).
  'hoodie_talk': YuraLoop('assets/yura/clips/hoodie_talk_loop.mp4', part: [0.0329, 0.0332, 0.93, 0.6099]),
  // Almost all of home_talk (x 30, y 3, 876 wide of 941x1672). Thin soft
  // edges: where her hand is raised in the picture must not show through.
  'home_talk': YuraLoop('assets/yura/clips/home_talk_loop.mp4', part: [0.0319, 0.0018, 0.9309, 0.9321], side: 0.015, bottom: 0.05),
};

/// Clips by "from>to". Sofa and sofa-talk are the same spot, so both lead
/// into the listening clip.
const yuraClips = {
  'home_sofa>home_listen': YuraClip('assets/yura/clips/sofa_listen.mp4'),
  'home_talk>home_listen': YuraClip('assets/yura/clips/sofa_listen.mp4'),
  'home_listen>work_thinking': YuraClip('assets/yura/clips/listen_think.mp4'),
  'work_thinking>work_talk': YuraClip('assets/yura/clips/think_talk.mp4'),
  'work_talk>work_listen': YuraClip('assets/yura/clips/desk_listen.mp4'),
};

/// Where the windows are in each picture (left, top, right, bottom, as parts
/// of the picture). Rain, snow and the sky are drawn only there; the exact
/// window shape is in assets/yura/win_(id).png.
const yuraWindows = <String, List<List<double>>>{
  'cook_serving': [
    [0.798, 0.0, 0.988, 0.048],
    [0.802, 0.054, 0.989, 0.201],
    [0.874, 0.21, 0.991, 0.354],
  ],
  'cook_talk': [
    [0.891, 0.079, 0.952, 0.217],
  ],
  'home_listen': [
    [0.558, 0.0, 0.704, 0.074],
    [0.728, 0.0, 0.971, 0.065],
    [0.728, 0.065, 0.97, 0.152],
  ],
  'home_music': [
    [0.334, 0.0, 0.536, 0.072],
    [0.817, 0.0, 1.0, 0.272],
    [0.666, 0.015, 0.807, 0.112],
  ],
  'home_noodles': [
    [0.754, 0.0, 0.874, 0.044],
    [0.895, 0.033, 1.0, 0.344],
    [0.752, 0.054, 0.876, 0.168],
  ],
  'home_phone': [
    [0.856, 0.0, 1.0, 0.129],
    [0.852, 0.131, 1.0, 0.278],
  ],
  'home_standing': [
    [0.897, 0.087, 1.0, 0.163],
    [0.897, 0.164, 1.0, 0.255],
    [0.898, 0.257, 1.0, 0.35],
  ],
  'home_talk': [
    [0.785, 0.022, 0.931, 0.105],
  ],
  'home_tea': [
    [0.241, 0.006, 0.38, 0.141],
    [0.919, 0.126, 1.0, 0.226],
  ],
  'night_sleeping': [
    [0.026, 0.0, 0.273, 0.055],
    [0.339, 0.0, 0.521, 0.102],
    [0.558, 0.0, 1.0, 0.295],
  ],
  'night_waking': [
    [0.0, 0.0, 0.661, 0.474],
    [0.72, 0.0, 1.0, 0.163],
    [0.889, 0.161, 1.0, 0.393],
  ],
  'special_kira': [
    [0.319, 0.0, 1.0, 0.275],
    [0.81, 0.316, 0.981, 0.361],
  ],
  'work_cheer': [
    [0.757, 0.0, 0.877, 0.065],
    [0.904, 0.051, 1.0, 0.218],
    [0.757, 0.068, 0.877, 0.228],
    [0.905, 0.227, 1.0, 0.357],
    [0.808, 0.237, 0.878, 0.341],
  ],
  'work_talk': [
    [0.70, 0.02, 1.0, 0.17],
    [0.81, 0.17, 1.0, 0.44],
  ],
  'work_listen': [
    [0.70, 0.02, 1.0, 0.45],
  ],
  'work_thinking': [
    [0.202, 0.0, 0.313, 0.065],
    [0.488, 0.0, 0.597, 0.059],
    [0.753, 0.0, 0.858, 0.056],
    [0.884, 0.034, 1.0, 0.163],
    [0.756, 0.056, 0.861, 0.175],
    [0.886, 0.164, 1.0, 0.348],
    [0.799, 0.18, 0.863, 0.314],
  ],
  'work_tired': [
    [0.751, 0.0, 0.871, 0.053],
    [0.895, 0.047, 1.0, 0.178],
    [0.751, 0.06, 0.872, 0.187],
    [0.896, 0.185, 1.0, 0.256],
    [0.794, 0.194, 0.872, 0.33],
    [0.896, 0.259, 1.0, 0.357],
  ],
  'work_typing': [
    [0.721, 0.0, 0.833, 0.042],
    [0.868, 0.036, 1.0, 0.218],
    [0.721, 0.055, 0.833, 0.224],
    [0.868, 0.227, 1.0, 0.361],
  ],
  'work_writing': [
    [0.747, 0.0, 0.911, 0.047],
    [0.945, 0.039, 1.0, 0.18],
    [0.748, 0.05, 0.911, 0.264],
    [0.793, 0.266, 0.912, 0.35],
  ],
};

/// What she wears when she goes out with Hiro (camera mode): her warm coat,
/// scarf and beanie in the cold months (October to April), her sweater otherwise.
String outsideOutfit(DateTime t) => t.month >= 10 || t.month <= 4 ? 'assets/yura/coat_stand_cut.webp' : 'assets/yura/stand_cut.webp';
