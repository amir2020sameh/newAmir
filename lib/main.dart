import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as m;
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:geolocator/geolocator.dart';
import 'package:quran/quran.dart' as quran;
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:speech_to_text/speech_recognition_error.dart' show SpeechRecognitionError;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:timezone/data/latest.dart' as tzd;
import 'package:timezone/timezone.dart' as tz;

part 'part_a.dart';
part 'part_b.dart';
part 'part_c.dart';
part 'part_d.dart';
part 'part_tasmee.dart';

const kRepo = String.fromEnvironment('REPO');
const kBuild = int.fromEnvironment('BUILD', defaultValue: 0);

Future<void> checkUpdate(BuildContext c) async {
  String msg;
  String? url;
  try {
    final rq = await HttpClient().getUrl(Uri.parse('https://api.github.com/repos/$kRepo/releases/latest'));
    rq.headers.set('Accept', 'application/vnd.github+json');
    final rs = await rq.close();
    final body = await rs.transform(utf8.decoder).join();
    if (rs.statusCode != 200) throw 'تعذّر الوصول (${rs.statusCode}). تأكد أن المستودع عام.';
    final latest = int.tryParse(((jsonDecode(body) as Map)['tag_name'] as String).split('.').last) ?? 0;
    if (latest > kBuild) {
      url = 'https://github.com/$kRepo/releases/latest/download/app-arm64-v8a-release.apk';
      msg = 'يوجد تحديث جديد (رقم $latest). اضغط تحميل ثم ثبّته فوق التطبيق الحالي.';
    } else {
      msg = 'أنت على آخر إصدار (رقم $kBuild).';
    }
  } catch (e) {
    msg = '$e';
  }
  if (!c.mounted) return;
  showDialog(
      context: c,
      builder: (d) => AlertDialog(
            title: const Text('تحديث التطبيق'),
            content: Text(msg),
            actions: [
              if (url != null) TextButton(onPressed: () => launchUrl(Uri.parse(url!), mode: LaunchMode.externalApplication), child: const Text('تحميل')),
              TextButton(onPressed: () => Navigator.pop(d), child: const Text('إغلاق')),
            ],
          ));
}

const gold = Color(0xFFD4AF37);
const green = Color(0xFF0F7A5F);

// ================= الإعدادات =================
class S extends ChangeNotifier {
  static final i = S();
  late SharedPreferences p;
  bool b(String k, bool d) => p.getBool(k) ?? d;
  int n(String k, int d) => p.getInt(k) ?? d;
  double f(String k, double d) => p.getDouble(k) ?? d;
  void bump() => notifyListeners();
  void set(String k, Object v) {
    if (v is bool) p.setBool(k, v);
    if (v is int) p.setInt(k, v);
    if (v is double) p.setDouble(k, v);
    if (v is String) p.setString(k, v);
    notifyListeners();
  }
}

final methods = <String, CalculationMethod>{
  'الهيئة المصرية': CalculationMethod.egyptian,
  'رابطة العالم الإسلامي': CalculationMethod.muslim_world_league,
  'أم القرى': CalculationMethod.umm_al_qura,
  'كراتشي': CalculationMethod.karachi,
  'أمريكا الشمالية': CalculationMethod.north_america,
};

PrayerTimes timesFor(Coordinates c, DateTime d) => PrayerTimes(
    c, DateComponents.from(d), methods.values.elementAt(S.i.n('method', 0)).getParameters());

Future<Coordinates> coords() async {
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
  if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
    throw 'فعّل إذن الموقع من إعدادات الهاتف';
  }
  final x = await Geolocator.getCurrentPosition();
  S.i.p.setDouble('lat', x.latitude);
  S.i.p.setDouble('lng', x.longitude);
  reschedule();
  return Coordinates(x.latitude, x.longitude);
}

// ================= الإشعارات =================
final np = FlutterLocalNotificationsPlugin();

void setLocalTz() {
  try {
    final now = DateTime.now().millisecondsSinceEpoch, off = DateTime.now().timeZoneOffset.inMilliseconds;
    final db = tz.timeZoneDatabase.locations;
    tz.Location? f = db['Africa/Cairo'];
    if (f == null || f.timeZone(now).offset != off) {
      f = db.values.firstWhere((l) => l.name.contains('/') && l.timeZone(now).offset == off, orElse: () => tz.UTC);
    }
    tz.setLocalLocation(f);
  } catch (_) {}
}

Future<void> initNotif() async {
  tzd.initializeTimeZones();
  setLocalTz();
  await np.initialize(
      const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher'), iOS: DarwinInitializationSettings()),
      onDidReceiveNotificationResponse: notifTap,
      onDidReceiveBackgroundNotificationResponse: notifTap);
  final an = np.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  await an?.requestNotificationsPermission();
  try {
    if (await an?.canScheduleExactNotifications() == false) await an?.requestExactAlarmsPermission();
  } catch (_) {}
}

const adhanCh = MethodChannel('muslim/adhan');

Future<void> nativeSchedule(int id, DateTime w, String snd) async {
  try {
    await adhanCh.invokeMethod('schedule', {'id': id, 'at': w.millisecondsSinceEpoch, 'sound': snd});
  } catch (e) {
    lastErr = 'native: $e';
  }
}

bool nativeAlertOk = true;

Future<bool> nativeAlert(int id, DateTime w, String title, String body, [String pray = '']) async {
  if (!nativeAlertOk) return false;
  try {
    final r = await adhanCh.invokeMethod('alert', {'id': id, 'at': w.millisecondsSinceEpoch, 'sound': 'chime', 'title': title, 'body': body, 'pray': pray});
    return r == true;
  } catch (e) {
    lastErr = 'alert: $e';
    nativeAlertOk = false; // الجزء الأصلي قديم أو غير متاح: نكمل بإشعارات عادية بدل ما نضيّع التنبيهات
    return false;
  }
}

Future<void> testAlert() async {
  lastErr = '';
  final w = DateTime.now().add(const Duration(seconds: 10));
  nativeAlertOk = true;
  if (Platform.isAndroid && await nativeAlert(4997, w, 'تجربة التنبيه', 'لو سمعت صوت التنبيه وظهر هذا الإشعار فالتنبيهات تعمل 👍')) {
  } else {
    await sched(4997, 'تجربة التنبيه', 'لو سمعت صوت التنبيه وظهر هذا الإشعار فالتنبيهات تعمل 👍', w, soonND);
  }
}

class _Life with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) reschedule();
  }
}

List<String> soundAssets = [];
final navKey = GlobalKey<NavigatorState>();

String lastErr = '';

Future<void> sched(int id, String t, String b, DateTime w, NotificationDetails det, [String? payload]) async {
  for (final md in [
    ...AndroidScheduleMode.values.where((m) => m.name == 'alarmClock'),
    AndroidScheduleMode.exactAllowWhileIdle,
    AndroidScheduleMode.inexactAllowWhileIdle
  ]) {
    try {
      await np.zonedSchedule(id, t, b, tz.TZDateTime.from(w, tz.local), det,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          androidScheduleMode: md,
          payload: payload);
      return;
    } catch (e) {
      lastErr = '${md.name}: $e';
    }
  }
}

NotificationDetails adhanND(String snd) => NotificationDetails(
    android: AndroidNotificationDetails(snd.isEmpty ? 'adhan_default' : 'adhan_silent', 'الأذان',
        importance: Importance.max,
        priority: Priority.max,
        playSound: snd.isEmpty),
    iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true));

// قنوات جديدة (v3) بصوت صريح على قناة المنبّه، عشان إعدادات القناة القديمة بتفضل ثابتة على الجهاز
const soonND = NotificationDetails(
    android: AndroidNotificationDetails('prayer_soon_v3', 'تنبيه قبل الصلاة',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        enableVibration: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        category: AndroidNotificationCategory.alarm),
    iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true));

const remND = NotificationDetails(
    android: AndroidNotificationDetails('prayer_remind_v3', 'تذكير تأكيد الصلاة',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        enableVibration: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        category: AndroidNotificationCategory.alarm,
        actions: [AndroidNotificationAction('prayed', 'صليت ✅', cancelNotification: true)]),
    iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true));

Future<String> diag() async {
  final an = np.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  final en = await an?.areNotificationsEnabled();
  final ex = await an?.canScheduleExactNotifications();
  var pend = 'غير معروف';
  try {
    pend = '${(await np.pendingNotificationRequests()).length}';
  } catch (e) {
    pend = 'خطأ ($e)';
  }
  return 'الإشعارات: ${en == true ? 'مفعّلة' : 'مقفولة'}\nالمنبهات الدقيقة: ${ex == true ? 'مسموحة' : 'غير مسموحة'}\nعدد الإشعارات المجدولة: $pend\nآخر خطأ: ${lastErr.isEmpty ? 'لا يوجد' : lastErr}';
}

Future<void> testAdhan() async {
  final snd = S.i.p.getString('adhanSound') ?? '';
  lastErr = '';
  final w = DateTime.now().add(const Duration(seconds: 15));
  if (snd.isNotEmpty) await nativeSchedule(4999, w, snd);
  await sched(4998, 'تجربة الأذان', 'حان الآن موعد الأذان', w, adhanND(snd));
}

bool _rs = false, _again = false;
Future<void> reschedule() async {
  if (_rs) {
    _again = true;
    return;
  }
  _rs = true;
  try {
    do {
      _again = false;
      await _reschedule();
    } while (_again);
  } finally {
    _rs = false;
  }
}

Future<void> _reschedule() async {
  final s = S.i, now = DateTime.now();
  const nd = NotificationDetails(
      android: AndroidNotificationDetails('azkar', 'التذكيرات',
          importance: Importance.high, priority: Priority.high));
  if (!(s.p.getBool('chV3') ?? false)) {
    try {
      final an = np.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      for (final c in ['prayer_soon', 'prayer_remind', 'prayer_remind2']) {
        await an?.deleteNotificationChannel(c);
      }
      s.p.setBool('chV3', true);
    } catch (_) {}
  }
  nativeAlertOk = true;
  await np.cancelAll();
  try {
    await adhanCh.invokeMethod('cancelAll');
  } catch (_) {}
  Future<void> at(int id, String t, String b, DateTime w, [NotificationDetails? det, String? pl]) async {
    if (!w.isAfter(now)) return;
    await sched(id, t, b, w, det ?? nd, pl);
  }

  // تنبيه بصوت: على أندرويد عبر المنبّه الأصلي (نفس مسار الأذان المضمون)، وعلى iOS عبر الإشعارات
  Future<void> al(int id, String t, String b, DateTime w, {NotificationDetails? det, String pl = '', String pray = ''}) async {
    if (!w.isAfter(now)) return;
    if (Platform.isAndroid && await nativeAlert(id, w, t, b, pray)) return;
    await sched(id, t, b, w, det ?? missND(b), pl.isEmpty ? null : pl);
  }

  final lat = s.p.getDouble('lat') ?? 30.0444, lng = s.p.getDouble('lng') ?? 31.2357;
  final snd = s.p.getString('adhanSound') ?? '';
  final ad = adhanND(snd);
  final fsnd = (s.b('fajrSpecial', true) && snd.isNotEmpty && !snd.startsWith('file:') && soundAssets.any((a) => a.contains('athan_al_fajer'))) ? 'athan_al_fajer_malek_chebae' : snd;
  for (var d = 0; d < (Platform.isIOS ? 3 : 7); d++) {
    final day = DateTime(now.year, now.month, now.day + d);
    if (s.b('morning', true)) {
      await at(1000 + d * 2, 'أذكار الصباح', 'حان وقت أذكار الصباح ☀️', day.add(Duration(minutes: s.n('mTime', 360))));
    }
    if (s.b('evening', true)) {
      await at(1001 + d * 2, 'أذكار المساء', 'حان وقت أذكار المساء 🌙', day.add(Duration(minutes: s.n('eTime', 1020))));
    }
    if (day.day == DateTime(day.year, day.month + 1, 0).day) {
      const mb = 'اضغط لمعرفة عدد صلواتك الكاملة والفائتة هذا الشهر';
      await al(8600000 + dayIdx(day), 'انتهى شهر ${monthNames[day.month - 1]}', mb, day.add(const Duration(hours: 22)), pl: 'month');
    }
    if (s.b('adhan', true) && lat != null && lng != null) {
      final t = timesFor(Coordinates(lat, lng), day);
      final l = {'الفجر': t.fajr, 'الظهر': t.dhuhr, 'العصر': t.asr, 'المغرب': t.maghrib, 'العشاء': t.isha};
      var k = 0;
      for (final e in l.entries) {
        final w = e.value.toLocal();
        if (snd.isNotEmpty && w.isAfter(now)) await nativeSchedule(5000 + d * 10 + k, w, k == 0 ? fsnd : snd);
        final nid = nidOf(day, k);
        final x = nid - 100000;
        final pn = (k == 1 && day.weekday == DateTime.friday) ? 'الجمعة' : e.key;
        final dk0 = dayKey(day);
        final pl = '$dk0|$k|$nid';
        final done = (((s.p.getInt('pray_$dk0') ?? 0) >> k) & 1) == 1;
        await at(nid, 'حان الآن موعد أذان ${e.key}', 'حيّ على الصلاة', w, ad, pl);
        if (s.b('soon', true)) {
          await al(6000000 + x, 'اقتربت صلاة $pn', 'متبقي 15 دقيقة على أذان ${e.key}', w.subtract(const Duration(minutes: 15)), det: soonND, pl: pl);
        }
        if (!done && s.b('missedNotif', true) && d < (Platform.isIOS ? 1 : 2)) {
          const mbody = 'خرج وقتها ولم تؤكد أداءها. صلِّها الآن قضاءً وعلِّم عليها من قسم الصلوات الفائتة';
          await al(3000000 + x, 'فاتتك صلاة $pn', mbody, prayerWindows(day)[k].$2, det: missND(mbody), pl: 'missed');
        }
        if (!done && s.b('remind', true) && d < (Platform.isIOS ? 1 : 2)) {
          final ends = [t.sunrise, t.asr, t.maghrib, t.isha];
          final cap = k < 4 ? m.min(100, ends[k].toLocal().difference(w).inMinutes - 5) : 100;
          final pray = '$dk0|$k|${[for (var r = 0; r < 12; r++) 7000000 + x * 12 + r, 3000000 + x].join(',')}';
          for (var r = 0; r * 10 + 10 <= cap && r < 10; r++) {
            await al(7000000 + x * 12 + r, 'لم تصلِّ $pn بعد!', 'اضغط "صليت ✅" لتأكيد صلاتك، وإلا سأذكّرك بعد 10 دقائق', w.add(Duration(minutes: 10 * (r + 1))), det: remND, pl: pl, pray: pray);
          }
        }
        k++;
      }
    }
  }
  if (s.b('qNotif', true)) {
    final l = missedList(days: 7);
    if (l.isNotEmpty) {
      final body = missedBody(l);
      for (var d = 0; d < (Platform.isIOS ? 2 : 3); d++) {
        final day = DateTime(now.year, now.month, now.day + d);
        await al(3500000 + d, 'صلوات فائتة تنتظر القضاء', body, day.add(Duration(minutes: s.n('qTime', 1200))), det: missND(body), pl: 'missed');
      }
    }
  }
  // تذكير بالصيام قبلها بيوم (ذكي: لو الموعد فات والصيام لسه قدامك يذكّرك مرة واحدة)
  for (var i = 0; i <= (Platform.isIOS ? 4 : 15); i++) {
    final target = DateTime(now.year, now.month, now.day + i);
    final l = fastingOn(target);
    if (l.isEmpty) continue;
    final w = prayerWindows(target);
    final body = '${l.join('\n')}\nالسحور قبل الفجر (${fmtT(w[0].$1)}) والإفطار عند المغرب (${fmtT(w[3].$1)})';
    var eve = DateTime(target.year, target.month, target.day - 1).add(Duration(minutes: s.n('fTime', 1260)));
    if (!eve.isAfter(now)) {
      final key = 'fl_${dayIdx(target)}';
      if (now.isBefore(w[0].$1) && !(s.p.getBool(key) ?? false)) {
        s.p.setBool(key, true);
        eve = now.add(const Duration(minutes: 1));
      } else {
        continue;
      }
    }
    await al(8000000 + dayIdx(target), i == 0 ? 'تذكير بصيام اليوم 🌙' : 'تذكير بصيام الغد 🌙', body, eve, det: missND(body), pl: 'fast');
  }
  // أوقات الصدقة
  for (var d = 0; d < (Platform.isIOS ? 4 : 15); d++) {
    final day = DateTime(now.year, now.month, now.day + d);
    final msg = sadaqaMessage(day);
    if (msg == null) continue;
    await al(8500000 + dayIdx(day), 'وقت الصدقة 🤲', msg, day.add(Duration(minutes: s.n('sTime', 540))), det: missND(msg), pl: 'sadaqa');
  }
}

// ================= البيانات =================
class Zikr {
  final String text;
  final int count;
  const Zikr(this.text, this.count);
}

const ayat =
    'اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ ۚ لَا تَأْخُذُهُ سِنَةٌ وَلَا نَوْمٌ ۚ لَهُ مَا فِي السَّمَاوَاتِ وَمَا فِي الْأَرْضِ ۗ مَنْ ذَا الَّذِي يَشْفَعُ عِنْدَهُ إِلَّا بِإِذْنِهِ ۚ يَعْلَمُ مَا بَيْنَ أَيْدِيهِمْ وَمَا خَلْفَهُمْ ۖ وَلَا يُحِيطُونَ بِشَيْءٍ مِنْ عِلْمِهِ إِلَّا بِمَا شَاءَ ۚ وَسِعَ كُرْسِيُّهُ السَّمَاوَاتِ وَالْأَرْضَ ۖ وَلَا يَئُودُهُ حِفْظُهُمَا ۚ وَهُوَ الْعَلِيُّ الْعَظِيمُ';
const mu = 'قُلْ هُوَ اللَّهُ أَحَدٌ، قُلْ أَعُوذُ بِرَبِّ الْفَلَقِ، قُلْ أَعُوذُ بِرَبِّ النَّاسِ';

const common = [
  Zikr(ayat, 1),
  Zikr(mu, 3),
  Zikr('بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ', 3),
  Zikr('رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ ﷺ نَبِيًّا', 3),
  Zikr('حَسْبِيَ اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ عَلَيْهِ تَوَكَّلْتُ وَهُوَ رَبُّ الْعَرْشِ الْعَظِيمِ', 7),
  Zikr('اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَٰهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ بِذَنْبِي فَاغْفِرْ لِي فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ', 1),
  Zikr('سُبْحَانَ اللَّهِ وَبِحَمْدِهِ', 100),
  Zikr('أَسْتَغْفِرُ اللَّهَ وَأَتُوبُ إِلَيْهِ', 100),
  Zikr('اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ', 10),
];

const moreAll = [
  Zikr('اللَّهُمَّ عَافِنِي فِي بَدَنِي، اللَّهُمَّ عَافِنِي فِي سَمْعِي، اللَّهُمَّ عَافِنِي فِي بَصَرِي، لَا إِلَٰهَ إِلَّا أَنْتَ', 3),
  Zikr('اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْكُفْرِ وَالْفَقْرِ، وَأَعُوذُ بِكَ مِنْ عَذَابِ الْقَبْرِ، لَا إِلَٰهَ إِلَّا أَنْتَ', 3),
  Zikr('اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَفْوَ وَالْعَافِيَةَ فِي دِينِي وَدُنْيَايَ وَأَهْلِي وَمَالِي، اللَّهُمَّ اسْتُرْ عَوْرَاتِي وَآمِنْ رَوْعَاتِي، اللَّهُمَّ احْفَظْنِي مِنْ بَيْنِ يَدَيَّ وَمِنْ خَلْفِي وَعَنْ يَمِينِي وَعَنْ شِمَالِي وَمِنْ فَوْقِي، وَأَعُوذُ بِعَظَمَتِكَ أَنْ أُغْتَالَ مِنْ تَحْتِي', 1),
  Zikr('يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ، أَصْلِحْ لِي شَأْنِي كُلَّهُ وَلَا تَكِلْنِي إِلَىٰ نَفْسِي طَرْفَةَ عَيْنٍ', 1),
  Zikr('سُبْحَانَ اللَّهِ وَبِحَمْدِهِ عَدَدَ خَلْقِهِ وَرِضَا نَفْسِهِ وَزِنَةَ عَرْشِهِ وَمِدَادَ كَلِمَاتِهِ', 3),
  Zikr('أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ شَرِّ مَا خَلَقَ', 3),
  Zikr('لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَىٰ كُلِّ شَيْءٍ قَدِيرٌ', 10),
];
const moreM = [
  Zikr('أَصْبَحْنَا عَلَىٰ فِطْرَةِ الْإِسْلَامِ، وَعَلَىٰ كَلِمَةِ الْإِخْلَاصِ، وَعَلَىٰ دِينِ نَبِيِّنَا مُحَمَّدٍ ﷺ، وَعَلَىٰ مِلَّةِ أَبِينَا إِبْرَاهِيمَ حَنِيفًا مُسْلِمًا وَمَا كَانَ مِنَ الْمُشْرِكِينَ', 1),
  Zikr('اللَّهُمَّ إِنِّي أَصْبَحْتُ أُشْهِدُكَ وَأُشْهِدُ حَمَلَةَ عَرْشِكَ وَمَلَائِكَتَكَ وَجَمِيعَ خَلْقِكَ أَنَّكَ أَنْتَ اللَّهُ لَا إِلَٰهَ إِلَّا أَنْتَ وَحْدَكَ لَا شَرِيكَ لَكَ، وَأَنَّ مُحَمَّدًا عَبْدُكَ وَرَسُولُكَ', 4),
  Zikr('اللَّهُمَّ مَا أَصْبَحَ بِي مِنْ نِعْمَةٍ أَوْ بِأَحَدٍ مِنْ خَلْقِكَ فَمِنْكَ وَحْدَكَ لَا شَرِيكَ لَكَ، فَلَكَ الْحَمْدُ وَلَكَ الشُّكْرُ', 1),
  Zikr('اللَّهُمَّ إِنِّي أَسْأَلُكَ عِلْمًا نَافِعًا وَرِزْقًا طَيِّبًا وَعَمَلًا مُتَقَبَّلًا', 1),
];
const moreE = [
  Zikr('أَمْسَيْنَا عَلَىٰ فِطْرَةِ الْإِسْلَامِ، وَعَلَىٰ كَلِمَةِ الْإِخْلَاصِ، وَعَلَىٰ دِينِ نَبِيِّنَا مُحَمَّدٍ ﷺ، وَعَلَىٰ مِلَّةِ أَبِينَا إِبْرَاهِيمَ حَنِيفًا مُسْلِمًا وَمَا كَانَ مِنَ الْمُشْرِكِينَ', 1),
  Zikr('اللَّهُمَّ إِنِّي أَمْسَيْتُ أُشْهِدُكَ وَأُشْهِدُ حَمَلَةَ عَرْشِكَ وَمَلَائِكَتَكَ وَجَمِيعَ خَلْقِكَ أَنَّكَ أَنْتَ اللَّهُ لَا إِلَٰهَ إِلَّا أَنْتَ وَحْدَكَ لَا شَرِيكَ لَكَ، وَأَنَّ مُحَمَّدًا عَبْدُكَ وَرَسُولُكَ', 4),
  Zikr('اللَّهُمَّ مَا أَمْسَىٰ بِي مِنْ نِعْمَةٍ أَوْ بِأَحَدٍ مِنْ خَلْقِكَ فَمِنْكَ وَحْدَكَ لَا شَرِيكَ لَكَ، فَلَكَ الْحَمْدُ وَلَكَ الشُّكْرُ', 1),
];

const sections = <String, List<Zikr>>{
  'أذكار الصباح': [
    Zikr('أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ', 1),
    Zikr('اللَّهُمَّ بِكَ أَصْبَحْنَا، وَبِكَ أَمْسَيْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ النُّشُورُ', 1),
    ...common,
    ...moreM,
    ...moreAll,
  ],
  'أذكار المساء': [
    Zikr('أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ', 1),
    Zikr('اللَّهُمَّ بِكَ أَمْسَيْنَا، وَبِكَ أَصْبَحْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ الْمَصِيرُ', 1),
    ...common,
    ...moreE,
    ...moreAll,
  ],
  'أذكار بعد الصلاة': [
    Zikr('أَسْتَغْفِرُ اللَّهَ', 3),
    Zikr('اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ، تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالْإِكْرَامِ', 1),
    Zikr('سُبْحَانَ اللَّهِ', 33),
    Zikr('الْحَمْدُ لِلَّهِ', 33),
    Zikr('اللَّهُ أَكْبَرُ', 33),
    Zikr('لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَىٰ كُلِّ شَيْءٍ قَدِيرٌ', 1),
    Zikr(ayat, 1),
  ],
  'أذكار النوم': [
    Zikr(ayat, 1),
    Zikr(mu, 3),
    Zikr('بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا', 1),
    Zikr('سُبْحَانَ اللَّهِ', 33),
    Zikr('الْحَمْدُ لِلَّهِ', 33),
    Zikr('اللَّهُ أَكْبَرُ', 34),
  ],
  'أذكار الاستيقاظ من النوم': [
    Zikr('الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَ مَا أَمَاتَنَا وَإِلَيْهِ النُّشُورُ', 1),
  ],
  'دعاء لبس الثوب': [
    Zikr('الْحَمْدُ لِلَّهِ الَّذِي كَسَانِي هَذَا وَرَزَقَنِيهِ مِنْ غَيْرِ حَوْلٍ مِنِّي وَلَا قُوَّةٍ', 1),
  ],
  'أذكار الخلاء': [
    Zikr('بِسْمِ اللَّهِ، اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْخُبُثِ وَالْخَبَائِثِ', 1),
    Zikr('غُفْرَانَكَ', 1),
  ],
  'أذكار الوضوء': [
    Zikr('بِسْمِ اللَّهِ', 1),
    Zikr('أَشْهَدُ أَنْ لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، وَأَشْهَدُ أَنَّ مُحَمَّدًا عَبْدُهُ وَرَسُولُهُ', 1),
  ],
  'أذكار المنزل': [
    Zikr('بِسْمِ اللَّهِ، تَوَكَّلْتُ عَلَى اللَّهِ، وَلَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ', 1),
    Zikr('بِسْمِ اللَّهِ وَلَجْنَا، وَبِسْمِ اللَّهِ خَرَجْنَا، وَعَلَى رَبِّنَا تَوَكَّلْنَا', 1),
  ],
  'أذكار المسجد': [
    Zikr('اللَّهُمَّ افْتَحْ لِي أَبْوَابَ رَحْمَتِكَ', 1),
    Zikr('اللَّهُمَّ إِنِّي أَسْأَلُكَ مِنْ فَضْلِكَ', 1),
  ],
  'أذكار الأذان': [
    Zikr('يُرَدِّدُ مِثْلَ مَا يَقُولُ الْمُؤَذِّنُ', 1),
    Zikr('اللَّهُمَّ رَبَّ هَذِهِ الدَّعْوَةِ التَّامَّةِ وَالصَّلَاةِ الْقَائِمَةِ، آتِ مُحَمَّدًا الْوَسِيلَةَ وَالْفَضِيلَةَ، وَابْعَثْهُ مَقَامًا مَحْمُودًا الَّذِي وَعَدْتَهُ', 1),
  ],
  'أذكار الطعام': [
    Zikr('بِسْمِ اللَّهِ', 1),
    Zikr('الْحَمْدُ لِلَّهِ الَّذِي أَطْعَمَنِي هَذَا وَرَزَقَنِيهِ مِنْ غَيْرِ حَوْلٍ مِنِّي وَلَا قُوَّةٍ', 1),
  ],
  'دعاء السفر': [
    Zikr('سُبْحَانَ الَّذِي سَخَّرَ لَنَا هَذَا وَمَا كُنَّا لَهُ مُقْرِنِينَ، وَإِنَّا إِلَىٰ رَبِّنَا لَمُنْقَلِبُونَ', 1),
  ],
  'دعاء الكرب والهم': [
    Zikr('لَا إِلَٰهَ إِلَّا اللَّهُ الْعَظِيمُ الْحَلِيمُ، لَا إِلَٰهَ إِلَّا اللَّهُ رَبُّ الْعَرْشِ الْعَظِيمِ، لَا إِلَٰهَ إِلَّا اللَّهُ رَبُّ السَّمَاوَاتِ وَرَبُّ الْأَرْضِ وَرَبُّ الْعَرْشِ الْكَرِيمِ', 1),
    Zikr('اللَّهُمَّ رَحْمَتَكَ أَرْجُو فَلَا تَكِلْنِي إِلَىٰ نَفْسِي طَرْفَةَ عَيْنٍ، وَأَصْلِحْ لِي شَأْنِي كُلَّهُ، لَا إِلَٰهَ إِلَّا أَنْتَ', 3),
  ],
  'تسابيح عظيمة': [
    Zikr('سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ', 10),
    Zikr('لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ', 10),
    Zikr('لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَىٰ كُلِّ شَيْءٍ قَدِيرٌ', 10),
    Zikr('سُبْحَانَ اللَّهِ وَالْحَمْدُ لِلَّهِ وَلَا إِلَٰهَ إِلَّا اللَّهُ وَاللَّهُ أَكْبَرُ', 10),
  ],
  'أذكار الصلاة': [
    Zikr('سُبْحَانَكَ اللَّهُمَّ وَبِحَمْدِكَ، وَتَبَارَكَ اسْمُكَ، وَتَعَالَىٰ جَدُّكَ، وَلَا إِلَٰهَ غَيْرُكَ', 1),
    Zikr('سُبْحَانَ رَبِّيَ الْعَظِيمِ', 3),
    Zikr('سَمِعَ اللَّهُ لِمَنْ حَمِدَهُ، رَبَّنَا وَلَكَ الْحَمْدُ', 1),
    Zikr('سُبْحَانَ رَبِّيَ الْأَعْلَىٰ', 3),
    Zikr('رَبِّ اغْفِرْ لِي، رَبِّ اغْفِرْ لِي', 1),
    Zikr('التَّحِيَّاتُ لِلَّهِ وَالصَّلَوَاتُ وَالطَّيِّبَاتُ، السَّلَامُ عَلَيْكَ أَيُّهَا النَّبِيُّ وَرَحْمَةُ اللَّهِ وَبَرَكَاتُهُ، السَّلَامُ عَلَيْنَا وَعَلَىٰ عِبَادِ اللَّهِ الصَّالِحِينَ، أَشْهَدُ أَنْ لَا إِلَٰهَ إِلَّا اللَّهُ وَأَشْهَدُ أَنَّ مُحَمَّدًا عَبْدُهُ وَرَسُولُهُ', 1),
    Zikr('اللَّهُمَّ صَلِّ عَلَىٰ مُحَمَّدٍ وَعَلَىٰ آلِ مُحَمَّدٍ، كَمَا صَلَّيْتَ عَلَىٰ إِبْرَاهِيمَ وَعَلَىٰ آلِ إِبْرَاهِيمَ، إِنَّكَ حَمِيدٌ مَجِيدٌ، اللَّهُمَّ بَارِكْ عَلَىٰ مُحَمَّدٍ وَعَلَىٰ آلِ مُحَمَّدٍ، كَمَا بَارَكْتَ عَلَىٰ إِبْرَاهِيمَ وَعَلَىٰ آلِ إِبْرَاهِيمَ، إِنَّكَ حَمِيدٌ مَجِيدٌ', 1),
    Zikr('اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنْ عَذَابِ جَهَنَّمَ، وَمِنْ عَذَابِ الْقَبْرِ، وَمِنْ فِتْنَةِ الْمَحْيَا وَالْمَمَاتِ، وَمِنْ شَرِّ فِتْنَةِ الْمَسِيحِ الدَّجَّالِ', 1),
  ],
  'دعاء الاستخارة': [
    Zikr('اللَّهُمَّ إِنِّي أَسْتَخِيرُكَ بِعِلْمِكَ، وَأَسْتَقْدِرُكَ بِقُدْرَتِكَ، وَأَسْأَلُكَ مِنْ فَضْلِكَ الْعَظِيمِ، فَإِنَّكَ تَقْدِرُ وَلَا أَقْدِرُ، وَتَعْلَمُ وَلَا أَعْلَمُ، وَأَنْتَ عَلَّامُ الْغُيُوبِ. اللَّهُمَّ إِنْ كُنْتَ تَعْلَمُ أَنَّ هَذَا الْأَمْرَ خَيْرٌ لِي فِي دِينِي وَمَعَاشِي وَعَاقِبَةِ أَمْرِي فَاقْدُرْهُ لِي وَيَسِّرْهُ لِي ثُمَّ بَارِكْ لِي فِيهِ، وَإِنْ كُنْتَ تَعْلَمُ أَنَّ هَذَا الْأَمْرَ شَرٌّ لِي فِي دِينِي وَمَعَاشِي وَعَاقِبَةِ أَمْرِي فَاصْرِفْهُ عَنِّي وَاصْرِفْنِي عَنْهُ، وَاقْدُرْ لِيَ الْخَيْرَ حَيْثُ كَانَ ثُمَّ أَرْضِنِي بِهِ', 1),
  ],
  'أذكار الصيام ورمضان': [
    Zikr('ذَهَبَ الظَّمَأُ وَابْتَلَّتِ الْعُرُوقُ وَثَبَتَ الْأَجْرُ إِنْ شَاءَ اللَّهُ', 1),
    Zikr('اللَّهُمَّ إِنَّكَ عَفُوٌّ تُحِبُّ الْعَفْوَ فَاعْفُ عَنِّي', 3),
    Zikr('اللَّهُمَّ أَهِلَّهُ عَلَيْنَا بِالْأَمْنِ وَالْإِيمَانِ وَالسَّلَامَةِ وَالْإِسْلَامِ، رَبِّي وَرَبُّكَ اللَّهُ', 1),
  ],
  'أذكار المطر والرعد': [
    Zikr('اللَّهُمَّ صَيِّبًا نَافِعًا', 3),
    Zikr('مُطِرْنَا بِفَضْلِ اللَّهِ وَرَحْمَتِهِ', 1),
    Zikr('سُبْحَانَ الَّذِي يُسَبِّحُ الرَّعْدُ بِحَمْدِهِ وَالْمَلَائِكَةُ مِنْ خِيفَتِهِ', 1),
  ],
  'المريض والميت': [
    Zikr('لَا بَأْسَ طَهُورٌ إِنْ شَاءَ اللَّهُ', 1),
    Zikr('إِنَّا لِلَّهِ وَإِنَّا إِلَيْهِ رَاجِعُونَ، اللَّهُمَّ أْجُرْنِي فِي مُصِيبَتِي وَأَخْلِفْ لِي خَيْرًا مِنْهَا', 1),
    Zikr('اللَّهُمَّ اغْفِرْ لَهُ وَارْحَمْهُ وَعَافِهِ وَاعْفُ عَنْهُ', 1),
    Zikr('السَّلَامُ عَلَيْكُمْ أَهْلَ الدِّيَارِ مِنَ الْمُؤْمِنِينَ وَالْمُسْلِمِينَ، وَإِنَّا إِنْ شَاءَ اللَّهُ بِكُمْ لَاحِقُونَ، نَسْأَلُ اللَّهَ لَنَا وَلَكُمُ الْعَافِيَةَ', 1),
  ],
  'العطاس والغضب': [
    Zikr('الْحَمْدُ لِلَّهِ', 1),
    Zikr('يَرْحَمُكَ اللَّهُ', 1),
    Zikr('يَهْدِيكُمُ اللَّهُ وَيُصْلِحُ بَالَكُمْ', 1),
    Zikr('أَعُوذُ بِاللَّهِ مِنَ الشَّيْطَانِ الرَّجِيمِ', 3),
  ],
  'دعاء الوالدين والأهل': [
    Zikr('رَبِّ ارْحَمْهُمَا كَمَا رَبَّيَانِي صَغِيرًا', 1),
    Zikr('رَبَّنَا هَبْ لَنَا مِنْ أَزْوَاجِنَا وَذُرِّيَّاتِنَا قُرَّةَ أَعْيُنٍ وَاجْعَلْنَا لِلْمُتَّقِينَ إِمَامًا', 1),
    Zikr('رَبِّ اجْعَلْنِي مُقِيمَ الصَّلَاةِ وَمِنْ ذُرِّيَّتِي، رَبَّنَا وَتَقَبَّلْ دُعَاءِ', 1),
  ],
  'الرزق والدين والعلم': [
    Zikr('اللَّهُمَّ اكْفِنِي بِحَلَالِكَ عَنْ حَرَامِكَ وَأَغْنِنِي بِفَضْلِكَ عَمَّنْ سِوَاكَ', 1),
    Zikr('اللَّهُمَّ إِنِّي أَسْأَلُكَ عِلْمًا نَافِعًا وَرِزْقًا طَيِّبًا وَعَمَلًا مُتَقَبَّلًا', 1),
    Zikr('رَبِّ زِدْنِي عِلْمًا', 3),
    Zikr('اللَّهُمَّ انْفَعْنِي بِمَا عَلَّمْتَنِي وَعَلِّمْنِي مَا يَنْفَعُنِي وَزِدْنِي عِلْمًا', 1),
  ],
  'الأدعية القرآنية': [
    Zikr('رَبَّنَا ظَلَمْنَا أَنفُسَنَا وَإِن لَّمْ تَغْفِرْ لَنَا وَتَرْحَمْنَا لَنَكُونَنَّ مِنَ الْخَاسِرِينَ', 1),
    Zikr('رَبَّنَا لَا تُؤَاخِذْنَا إِن نَّسِينَا أَوْ أَخْطَأْنَا', 1),
    Zikr('رَبَّنَا لَا تُزِغْ قُلُوبَنَا بَعْدَ إِذْ هَدَيْتَنَا وَهَبْ لَنَا مِن لَّدُنكَ رَحْمَةً ۚ إِنَّكَ أَنتَ الْوَهَّابُ', 1),
    Zikr('رَبَّنَا اغْفِرْ لِي وَلِوَالِدَيَّ وَلِلْمُؤْمِنِينَ يَوْمَ يَقُومُ الْحِسَابُ', 1),
    Zikr('حَسْبُنَا اللَّهُ وَنِعْمَ الْوَكِيلُ', 3),
  ],
  'الحج والعمرة': [
    Zikr('لَبَّيْكَ اللَّهُمَّ لَبَّيْكَ، لَبَّيْكَ لَا شَرِيكَ لَكَ لَبَّيْكَ، إِنَّ الْحَمْدَ وَالنِّعْمَةَ لَكَ وَالْمُلْكَ، لَا شَرِيكَ لَكَ', 3),
    Zikr('رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ', 7),
  ],
  'أدعية متنوعة': [
    Zikr('رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ', 1),
    Zikr('رَبِّ اشْرَحْ لِي صَدْرِي وَيَسِّرْ لِي أَمْرِي', 1),
    Zikr('اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَفْوَ وَالْعَافِيَةَ فِي الدُّنْيَا وَالْآخِرَةِ', 1),
    Zikr('لَا إِلَٰهَ إِلَّا أَنْتَ سُبْحَانَكَ إِنِّي كُنْتُ مِنَ الظَّالِمِينَ', 1),
    Zikr('اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْهَمِّ وَالْحَزَنِ وَالْعَجْزِ وَالْكَسَلِ وَالْبُخْلِ وَالْجُبْنِ وَضَلَعِ الدَّيْنِ وَغَلَبَةِ الرِّجَالِ', 1),
    Zikr('يَا مُقَلِّبَ الْقُلُوبِ ثَبِّتْ قَلْبِي عَلَى دِينِكَ', 1),
  ],
};

final names =
    'الله،الرحمن،الرحيم،الملك،القدوس،السلام،المؤمن،المهيمن،العزيز،الجبار،المتكبر،الخالق،البارئ،المصور،الغفار،القهار،الوهاب،الرزاق،الفتاح،العليم،القابض،الباسط،الخافض،الرافع،المعز،المذل،السميع،البصير،الحكم،العدل،اللطيف،الخبير،الحليم،العظيم،الغفور،الشكور،العلي،الكبير،الحفيظ،المقيت،الحسيب،الجليل،الكريم،الرقيب،المجيب،الواسع،الحكيم،الودود،المجيد،الباعث،الشهيد،الحق،الوكيل،القوي،المتين،الولي،الحميد،المحصي،المبدئ،المعيد،المحيي،المميت،الحي،القيوم،الواجد،الماجد،الواحد،الأحد،الصمد،القادر،المقتدر،المقدم،المؤخر،الأول،الآخر،الظاهر،الباطن،الوالي،المتعالي،البر،التواب،المنتقم،العفو،الرؤوف،مالك الملك،ذو الجلال والإكرام،المقسط،الجامع،الغني،المغني،المانع،الضار،النافع،النور،الهادي،البديع،الباقي،الوارث،الرشيد،الصبور'
        .split('،');

// ================= التطبيق والتصميم =================
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  S.i.p = await SharedPreferences.getInstance();
  WidgetsBinding.instance.addObserver(_Life());
  if (Platform.isAndroid) {
    try {
      final mf = await AssetManifest.loadFromAssetBundle(rootBundle);
      final l = mf.listAssets().where((a) => a.startsWith('assets/sounds/')).toList()..sort();
      soundAssets = l;
      if (l.isNotEmpty && S.i.p.getString('adhanSound') == null) {
        final pick = l.firstWhere((a) => a.contains('makkah'), orElse: () => l.first);
        S.i.p.setString('adhanSound', pick.split('/').last.split('.').first);
      }
    } catch (_) {}
  }
  trackStartMs();
  await initNotif();
  reschedule();
  runApp(const App());
  Future.delayed(const Duration(seconds: 3), monthSummaryPrompt);
  coords().then((_) {}, onError: (_) {});
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: S.i,
        builder: (_, __) => MaterialApp(
          title: 'مسلم',
          debugShowCheckedModeBanner: false,
          navigatorKey: navKey,
          themeMode: S.i.b('dark', true) ? ThemeMode.dark : ThemeMode.light,
          theme: ThemeData(colorSchemeSeed: green, useMaterial3: true, pageTransitionsTheme: pt),
          darkTheme: ThemeData(colorSchemeSeed: green, brightness: Brightness.dark, useMaterial3: true, pageTransitionsTheme: pt),
          builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
          home: const Home(),
        ),
      );
}

bool dk(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

Widget pg(BuildContext c, String t, Widget b, {List<Widget> a = const []}) => Stack(children: [
      const Positioned.fill(child: Bg()),
      Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
            backgroundColor: Colors.transparent,
            centerTitle: true,
            title: Text(t, style: const TextStyle(fontWeight: FontWeight.bold)),
            actions: a),
        body: SafeArea(child: b),
      ),
    ]);

const pt = PageTransitionsTheme(builders: {TargetPlatform.android: FadeScale(), TargetPlatform.iOS: FadeScale()});

class FadeScale extends PageTransitionsBuilder {
  const FadeScale();
  @override
  Widget buildTransitions<T>(PageRoute<T> r, BuildContext c, Animation<double> a, Animation<double> s, Widget child) {
    final cv = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
    return FadeTransition(
        opacity: cv,
        child: SlideTransition(
            position: Tween(begin: const Offset(0, .06), end: Offset.zero).animate(cv),
            child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(cv), child: child)));
  }
}

class Bg extends StatefulWidget {
  const Bg({super.key});
  @override
  State<Bg> createState() => _BgS();
}

class _BgS extends State<Bg> with SingleTickerProviderStateMixin {
  late final ac = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat(reverse: true);
  @override
  void dispose() {
    ac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final d = dk(c);
    return AnimatedBuilder(
        animation: ac,
        builder: (_, __) => Container(
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.lerp(Alignment.topLeft, Alignment.topRight, ac.value)!,
                    end: Alignment.lerp(Alignment.bottomRight, Alignment.bottomLeft, ac.value)!,
                    colors: d
                        ? const [Color(0xFF04201B), Color(0xFF0B4538), Color(0xFF062B24)]
                        : const [Color(0xFFF1FAF6), Color(0xFFCFE9DF), Color(0xFFE6F5EE)])),
            child: const RepaintBoundary(child: CustomPaint(painter: Pat(), size: Size.infinite))));
  }
}

class Pat extends CustomPainter {
  const Pat();
  @override
  void paint(Canvas cv, Size s) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..color = gold.withOpacity(.07);
    for (var x = 0.0; x < s.width + 64; x += 64) {
      for (var y = 0.0; y < s.height + 64; y += 64) {
        cv.save();
        cv.translate(x, y);
        cv.drawRect(Rect.fromCenter(center: Offset.zero, width: 34, height: 34), p);
        cv.rotate(m.pi / 4);
        cv.drawRect(Rect.fromCenter(center: Offset.zero, width: 34, height: 34), p);
        cv.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

class Fx extends StatelessWidget {
  final int i;
  final Widget child;
  const Fx(this.i, this.child, {super.key});
  @override
  Widget build(BuildContext c) => TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 450 + i * 80),
      curve: Curves.easeOutCubic,
      builder: (_, v, ch) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 28 * (1 - v)), child: ch)),
      child: child);
}

class Float extends StatefulWidget {
  const Float({super.key});
  @override
  State<Float> createState() => _FloatS();
}

class _FloatS extends State<Float> with SingleTickerProviderStateMixin {
  late final ac = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat(reverse: true);
  @override
  void dispose() {
    ac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => AnimatedBuilder(
      animation: ac,
      builder: (_, __) => Transform.translate(
          offset: Offset(0, -8 * Curves.easeInOut.transform(ac.value)),
          child: Container(
              decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: gold.withOpacity(.2 + .35 * ac.value), blurRadius: 24 + 16 * ac.value)]),
              child: const Icon(Icons.nightlight_round, color: gold, size: 46))));
}

class SoundPicker extends StatefulWidget {
  const SoundPicker({super.key});
  @override
  State<SoundPicker> createState() => _SPS();
}

class _SPS extends State<SoundPicker> {
  final pl = AudioPlayer();
  List<String> ids = [];
  String? playing;
  String nm(String a) => a.split('/').last.split('.').first;

  Future<Directory> dir() async =>
      Directory('${(await getApplicationDocumentsDirectory()).path}/adhan').create(recursive: true);

  Future<void> load() async {
    final mf = await AssetManifest.loadFromAssetBundle(rootBundle);
    final a = mf.listAssets().where((x) => x.startsWith('assets/sounds/')).toList()..sort();
    final f = (await dir()).listSync().whereType<File>().map((x) => 'file:${x.path}').toList()..sort();
    if (mounted) setState(() => ids = [...a, ...f]);
  }

  @override
  void initState() {
    super.initState();
    load();
    pl.onPlayerComplete.listen((_) {
      if (mounted) setState(() => playing = null);
    });
  }

  @override
  void dispose() {
    pl.dispose();
    super.dispose();
  }

  Future<void> toggle(String a) async {
    if (playing == a) {
      await pl.stop();
      setState(() => playing = null);
      return;
    }
    setState(() => playing = a);
    await pl.play(a.startsWith('file:') ? DeviceFileSource(a.substring(5)) : AssetSource(a.replaceFirst('assets/', '')));
  }

  void sel(String? v) {
    S.i.set('adhanSound', v!);
    setState(() {});
    reschedule();
  }

  Future<void> pick() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.audio);
    final src = r?.files.single.path;
    if (src == null) return;
    await File(src).copy('${(await dir()).path}/${src.split('/').last}');
    await load();
  }

  Future<void> fromUrl() async {
    final ctl = TextEditingController();
    final u = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
              title: const Text('رابط ملف الأذان (mp3)'),
              content: TextField(controller: ctl, textDirection: TextDirection.ltr, decoration: const InputDecoration(hintText: 'https://...mp3')),
              actions: [TextButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('تحميل'))],
            ));
    if (u == null || u.isEmpty) return;
    try {
      final res = await (await HttpClient().getUrl(Uri.parse(u))).close();
      if (res.statusCode != 200) throw 'خطأ ${res.statusCode}';
      var name = Uri.parse(u).pathSegments.last;
      if (!name.contains('.')) name += '.mp3';
      await res.pipe(File('${(await dir()).path}/$name').openWrite());
      await load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر التحميل: $e')));
    }
  }

  Future<void> del(String a) async {
    await File(a.substring(5)).delete();
    if (S.i.p.getString('adhanSound') == a) sel('');
    await load();
  }

  @override
  Widget build(BuildContext c) {
    final cur = S.i.p.getString('adhanSound') ?? '';
    return G(
        child: Column(children: [
      const ListTile(title: Text('صوت الأذان')),
      RadioListTile<String>(title: const Text('صوت النظام'), value: '', groupValue: cur, onChanged: sel),
      for (final a in ids)
        RadioListTile<String>(
            title: Text(soundNames[nm(a)] ?? nm(a).replaceAll('_', ' ')),
            subtitle: a.startsWith('file:') ? const Text('أضفته أنت') : null,
            value: a.startsWith('file:') ? a : nm(a),
            groupValue: cur,
            onChanged: sel,
            secondary: Row(mainAxisSize: MainAxisSize.min, children: [
              if (a.startsWith('file:')) IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => del(a)),
              IconButton(
                  icon: Icon(playing == a ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded, color: gold, size: 34),
                  onPressed: () => toggle(a)),
            ])),
      Padding(
          padding: const EdgeInsets.all(8),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(onPressed: pick, icon: const Icon(Icons.folder_open), label: const Text('من الجهاز')),
            FilledButton.icon(onPressed: fromUrl, icon: const Icon(Icons.link), label: const Text('من رابط')),
          ])),
    ]));
  }
}
