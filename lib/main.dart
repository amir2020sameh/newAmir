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
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:timezone/data/latest.dart' as tzd;
import 'package:timezone/timezone.dart' as tz;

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

class _Life with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) reschedule();
  }
}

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
        playSound: snd.isEmpty,
        actions: const [AndroidNotificationAction('prayed', 'صليت ✅', cancelNotification: true)]),
    iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true));

const remND = NotificationDetails(
    android: AndroidNotificationDetails('prayer_remind', 'تذكير الصلاة',
        importance: Importance.high,
        priority: Priority.high,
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
  await np.cancelAll();
  for (var i = 0; i < 100; i++) {
    try {
      await adhanCh.invokeMethod('cancel', {'id': 5000 + i});
    } catch (_) {}
  }
  Future<void> at(int id, String t, String b, DateTime w, [NotificationDetails? det, String? pl]) async {
    if (!w.isAfter(now)) return;
    await sched(id, t, b, w, det ?? nd, pl);
  }

  final lat = s.p.getDouble('lat') ?? 30.0444, lng = s.p.getDouble('lng') ?? 31.2357;
  final snd = s.p.getString('adhanSound') ?? '';
  final ad = adhanND(snd);
  final rem = Platform.isIOS ? [20] : [10, 25, 45];
  for (var d = 0; d < (Platform.isIOS ? 3 : 7); d++) {
    final day = DateTime(now.year, now.month, now.day + d);
    if (s.b('morning', true)) {
      await at(1000 + d * 2, 'أذكار الصباح', 'حان وقت أذكار الصباح ☀️', day.add(Duration(minutes: s.n('mTime', 360))));
    }
    if (s.b('evening', true)) {
      await at(1001 + d * 2, 'أذكار المساء', 'حان وقت أذكار المساء 🌙', day.add(Duration(minutes: s.n('eTime', 1020))));
    }
    if (s.b('adhan', true) && lat != null && lng != null) {
      final t = timesFor(Coordinates(lat, lng), day);
      final l = {'الفجر': t.fajr, 'الظهر': t.dhuhr, 'العصر': t.asr, 'المغرب': t.maghrib, 'العشاء': t.isha};
      var k = 0;
      for (final e in l.entries) {
        final w = e.value.toLocal();
        if (snd.isNotEmpty && w.isAfter(now)) await nativeSchedule(5000 + d * 10 + k, w, snd);
        final nid = nidOf(day, k);
        final dk0 = dayKey(day);
        final pl = '$dk0|$k|$nid';
        final done = (((s.p.getInt('pray_$dk0') ?? 0) >> k) & 1) == 1;
        await at(nid, 'حان الآن موعد أذان ${e.key}', 'حيّ على الصلاة', w, ad, pl);
        if (!done && s.b('remind', true)) {
          for (var r = 0; r < rem.length; r++) {
            await at(1000000 + (nid - 100000) * 4 + r, 'هل صليت ${e.key}؟', 'اضغط "صليت" لتأكيد صلاتك', w.add(Duration(minutes: rem[r])), remND, pl);
          }
        }
        k++;
      }
    }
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
  if (Platform.isAndroid && S.i.p.getString('adhanSound') == null) {
    try {
      final mf = await AssetManifest.loadFromAssetBundle(rootBundle);
      final l = mf.listAssets().where((a) => a.startsWith('assets/sounds/')).toList()..sort();
      if (l.isNotEmpty) {
        final pick = l.firstWhere((a) => a.contains('makkah'), orElse: () => l.first);
        S.i.p.setString('adhanSound', pick.split('/').last.split('.').first);
      }
    } catch (_) {}
  }
  await initNotif();
  reschedule();
  runApp(const App());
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

class G extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsets pad;
  const G({super.key, required this.child, this.onTap, this.color, this.pad = const EdgeInsets.all(16)});
  @override
  State<G> createState() => _GS();
}

class _GS extends State<G> {
  bool dn = false;
  @override
  Widget build(BuildContext c) => Listener(
      onPointerDown: (_) => setState(() => dn = true),
      onPointerUp: (_) => setState(() => dn = false),
      onPointerCancel: (_) => setState(() => dn = false),
      child: AnimatedScale(
          scale: dn && widget.onTap != null ? .96 : 1,
          duration: const Duration(milliseconds: 110),
          child: _G0(onTap: widget.onTap, color: widget.color, pad: widget.pad, child: widget.child)));
}

class _G0 extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsets pad;
  const _G0({super.key, required this.child, this.onTap, this.color, this.pad = const EdgeInsets.all(16)});
  @override
  Widget build(BuildContext c) {
    final r = BorderRadius.circular(24);
    return Material(
      color: color ?? (dk(c) ? Colors.white.withOpacity(.08) : Colors.white.withOpacity(.8)),
      borderRadius: r,
      child: InkWell(
        borderRadius: r,
        onTap: onTap,
        child: Container(
          padding: pad,
          decoration: BoxDecoration(borderRadius: r, border: Border.all(color: gold.withOpacity(.3))),
          child: child,
        ),
      ),
    );
  }
}

// ================= الرئيسية =================
class Home extends StatelessWidget {
  const Home({super.key});
  @override
  Widget build(BuildContext context) {
    final tiles = <(String, IconData, Color, Widget)>[
      ('أذكار الصباح', Icons.wb_sunny_rounded, const Color(0xFFF2A93B), const Adhkar('أذكار الصباح')),
      ('أذكار المساء', Icons.nights_stay_rounded, const Color(0xFF6C63D9), const Adhkar('أذكار المساء')),
      ('بعد الصلاة', Icons.mosque_rounded, green, const Adhkar('أذكار بعد الصلاة')),
      ('أذكار النوم', Icons.bedtime_rounded, const Color(0xFF3F7BD6), const Adhkar('أذكار النوم')),
      ('كل الأذكار', Icons.list_alt_rounded, const Color(0xFF2E9E6B), const Cats()),
      ('قصص الأنبياء', Icons.auto_stories_rounded, const Color(0xFFEF6C00), const StoriesPage()),
      ('الأحاديث', Icons.format_quote_rounded, const Color(0xFF5C6BC0), const HadithPage()),
      ('تعليم الأطفال', Icons.child_care_rounded, const Color(0xFFFF7043), const KidsPage()),
      ('ورد اليوم', Icons.event_available_rounded, const Color(0xFF00897B), const WirdPage()),
      ('تفسير القرآن', Icons.lightbulb_rounded, const Color(0xFFFBC02D), TafsirPage(S.i.n('lastPage', 1))),
      ('صلواتي', Icons.check_circle_outline_rounded, const Color(0xFF43A047), const PrayersPage()),
      ('حاسبة الزكاة', Icons.calculate_rounded, const Color(0xFF26A69A), const ZakatPage()),
      ('المصحف', Icons.menu_book_rounded, const Color(0xFFB8860B), const SurahList()),
      ('مواقيت الصلاة', Icons.access_time_filled_rounded, const Color(0xFFD9534F), const PrayerPage()),
      ('القبلة', Icons.explore_rounded, const Color(0xFF16A085), const QiblaPage()),
      ('المسبحة', Icons.touch_app_rounded, const Color(0xFF8E5BD0), const Tasbih()),
      ('أسماء الله الحسنى', Icons.auto_awesome_rounded, gold, const NamesPage()),
      ('أدعية متنوعة', Icons.favorite_rounded, const Color(0xFFE0568C), const Adhkar('أدعية متنوعة')),
    ];
    final name = names[DateTime.now().day % names.length];
    return pg(
      context,
      'مسلم',
      ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(colors: [Color(0xFF0F7A5F), Color(0xFF0A4D3C)]),
            boxShadow: [BoxShadow(color: green.withOpacity(.4), blurRadius: 20, offset: const Offset(0, 8))],
          ),
          child: Column(children: [
            const Float(),
            const Text('السلام عليكم ورحمة الله', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(hijriNow(), style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 10),
            const Text('اسم الله اليوم', style: TextStyle(color: Colors.white70)),
            Text(name, style: const TextStyle(color: gold, fontSize: 34, fontWeight: FontWeight.bold)),
          ]),
        ),
        const SizedBox(height: 16),
        const NextPrayer(),
        const SizedBox(height: 16),
        const DailyAyah(),
        const SizedBox(height: 16),
        const DailyHadith(),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: 1.15,
          children: [
            for (final t in tiles)
              Fx(tiles.indexOf(t), G(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => t.$4)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  CircleAvatar(radius: 26, backgroundColor: t.$3.withOpacity(.18), child: Icon(t.$2, color: t.$3, size: 30)),
                  const SizedBox(height: 10),
                  Text(t.$1, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ]),
              )),
          ],
        ),
      ]),
      a: [
        IconButton(
            icon: const Icon(Icons.settings_rounded),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Settings()))),
      ],
    );
  }
}

// ================= الأذكار (تقدّم يومي محفوظ) =================
class Adhkar extends StatefulWidget {
  final String title;
  const Adhkar(this.title, {super.key});
  @override
  State<Adhkar> createState() => _AdhkarState();
}

class _AdhkarState extends State<Adhkar> {
  late final items = sections[widget.title]!;
  late List<int> left = items.map((e) => e.count).toList();
  String get key => 'p_${widget.title}';
  String get today => DateTime.now().toString().substring(0, 10);

  @override
  void initState() {
    super.initState();
    final v = S.i.p.getString(key)?.split('|');
    if (v != null && v[0] == today) {
      final l = v[1].split(',').map(int.parse).toList();
      if (l.length == left.length) left = l;
    }
  }

  void save() => S.i.p.setString(key, '$today|${left.join(',')}');

  @override
  Widget build(BuildContext context) {
    final done = left.where((e) => e == 0).length;
    final fs = S.i.f('fs', 22);
    return pg(
      context,
      widget.title,
      Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: TweenAnimationBuilder<double>(tween: Tween(end: done / items.length), duration: const Duration(milliseconds: 500), curve: Curves.easeOut, builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 10, color: gold)),
          ),
        ),
        if (done == items.length)
          Fx(0, const Padding(padding: EdgeInsets.all(8), child: Text('تقبّل الله طاعتك 🤍', style: TextStyle(color: gold, fontSize: 20, fontWeight: FontWeight.bold)))),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final fin = left[i] == 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: G(
                  color: fin ? green.withOpacity(.35) : null,
                  onTap: fin
                      ? null
                      : () {
                          if (S.i.b('vib', true)) HapticFeedback.lightImpact();
                          setState(() => left[i]--);
                          save();
                        },
                  child: Column(children: [
                    Text(items[i].text, textAlign: TextAlign.center, style: TextStyle(fontSize: fs, height: 2)),
                    const SizedBox(height: 10),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      transitionBuilder: (w, a) => ScaleTransition(scale: a, child: w),
                      child: fin
                          ? const Icon(Icons.check_circle_rounded, key: ValueKey('d'), color: gold, size: 32)
                          : CircleAvatar(key: ValueKey(left[i]), backgroundColor: gold, foregroundColor: Colors.black, child: Text('${left[i]}', style: const TextStyle(fontWeight: FontWeight.bold))),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
      a: [
        IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              setState(() => left = items.map((e) => e.count).toList());
              save();
            }),
      ],
    );
  }
}

// ================= المصحف =================
class SurahList extends StatelessWidget {
  const SurahList({super.key});
  @override
  Widget build(BuildContext context) {
    final last = S.i.n('lastPage', 0);
    return pg(
      context,
      'المصحف',
      ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: 114 + (last > 0 ? 1 : 0),
        itemBuilder: (_, i) {
          if (last > 0 && i == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: G(
                color: gold.withOpacity(.25),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MushafPage(last))),
                child: Text('متابعة القراءة: صفحة $last', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            );
          }
          final n = i + 1 - (last > 0 ? 1 : 0);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: G(
              pad: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MushafPage(quran.getPageNumber(n, 1)))),
              child: Row(children: [
                CircleAvatar(backgroundColor: gold.withOpacity(.25), child: Text('$n')),
                const SizedBox(width: 14),
                Expanded(child: Text('سورة ${quran.getSurahNameArabic(n)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600))),
                Text('${quran.getVerseCount(n)} آية', style: const TextStyle(color: Colors.grey)),
              ]),
            ),
          );
        },
      ),
    );
  }
}

const reciters = <String, String>{
  'عبد الرحمن السديس — الحرم المكي': 'Abdurrahmaan_As-Sudais_192kbps',
  'سعود الشريم — الحرم المكي': 'Saood_ash-Shuraym_128kbps',
  'ماهر المعيقلي — الحرم المكي': 'Maher_AlMuaiqly_128kbps',
  'مشاري العفاسي': 'Alafasy_128kbps',
  'عبد الباسط عبد الصمد': 'Abdul_Basit_Murattal_192kbps',
  'محمود خليل الحصري': 'Husary_128kbps',
  'محمد صديق المنشاوي': 'Minshawy_Murattal_128kbps',
  'ياسر الدوسري': 'Yasser_Ad-Dussary_128kbps',
};

class MushafPage extends StatefulWidget {
  final int page;
  const MushafPage(this.page, {super.key});
  @override
  State<MushafPage> createState() => _MPS();
}

class _MPS extends State<MushafPage> {
  late final pc = PageController(initialPage: widget.page - 1);
  final ap = AudioPlayer();
  late int cur = widget.page;
  bool playing = false;
  int run = 0;

  @override
  void initState() {
    super.initState();
    S.i.p.setInt('lastPage', cur);
  }

  @override
  void dispose() {
    run++;
    ap.dispose();
    pc.dispose();
    super.dispose();
  }

  String url(int s, int v) =>
      'https://everyayah.com/data/${reciters.values.elementAt(S.i.n('reciter', 0))}/${s.toString().padLeft(3, '0')}${v.toString().padLeft(3, '0')}.mp3';

  Future<void> togglePlay() async {
    if (playing) {
      run++;
      await ap.stop();
      setState(() => playing = false);
      return;
    }
    final my = ++run;
    setState(() => playing = true);
    var pg = cur;
    try {
      while (my == run && pg <= 604) {
        for (final d in quran.getPageData(pg)) {
          final s = d['surah'] as int, a = d['start'] as int, b = d['end'] as int;
          for (var v = a; v <= b; v++) {
            if (my != run) return;
            await ap.play(UrlSource(url(s, v)));
            await ap.onPlayerComplete.first.timeout(const Duration(minutes: 3));
          }
        }
        if (my != run) return;
        pg++;
        if (pg <= 604 && mounted) pc.animateToPage(pg - 1, duration: const Duration(milliseconds: 400), curve: Curves.easeOut);
      }
    } catch (_) {
      if (mounted && my == run) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر تشغيل الصوت، تأكد من الإنترنت')));
      }
    }
    if (mounted && my == run) setState(() => playing = false);
  }

  Future<void> pickReciter() async {
    final i = await showDialog<int>(
        context: context,
        builder: (c) => SimpleDialog(title: const Text('اختر القارئ'), children: [
              for (var k = 0; k < reciters.length; k++)
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(c, k),
                    child: Text(reciters.keys.elementAt(k), style: TextStyle(fontSize: 16, color: k == S.i.n('reciter', 0) ? gold : null))),
            ]));
    if (i != null) {
      S.i.set('reciter', i);
      if (playing) await togglePlay();
    }
  }

  TextStyle st(double f) => TextStyle(fontFamily: 'QuranFont', fontSize: f, height: 1.9, color: dk(context) ? Colors.white : const Color(0xFF1B1B1B));

  Widget one(int pg) {
    final spans = <InlineSpan>[];
    for (final d in quran.getPageData(pg)) {
      final s = d['surah'] as int, a = d['start'] as int, b = d['end'] as int;
      if (a == 1) {
        spans.add(TextSpan(text: 'سُورَةُ ${quran.getSurahNameArabic(s)}\n', style: const TextStyle(color: gold, fontWeight: FontWeight.bold)));
        if (s != 1 && s != 9) spans.add(const TextSpan(text: 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ\n'));
      }
      final sb = StringBuffer();
      for (var v = a; v <= b; v++) {
        sb.write('${quran.getVerse(s, v, verseEndSymbol: true)} ');
      }
      spans.add(TextSpan(text: sb.toString()));
    }
    return LayoutBuilder(builder: (c, bc) {
      final w = bc.maxWidth - 52, h = bc.maxHeight - 76;
      var lo = 12.0, hi = 42.0;
      for (var i = 0; i < 9; i++) {
        final mid = (lo + hi) / 2;
        final tp = TextPainter(text: TextSpan(style: st(mid), children: spans), textDirection: TextDirection.rtl, textAlign: TextAlign.justify)..layout(maxWidth: w);
        if (tp.height <= h) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      return Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
          child: Column(children: [
            Expanded(
                child: G(
                    pad: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Center(child: Text.rich(TextSpan(style: st(lo), children: spans), textAlign: TextAlign.justify, textDirection: TextDirection.rtl)))),
            Padding(padding: const EdgeInsets.only(top: 4), child: Text('$pg', style: const TextStyle(color: gold, fontSize: 16))),
          ]));
    });
  }

  Future<void> goTo() async {
    final ctl = TextEditingController();
    final v = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
              title: const Text('اذهب إلى صفحة (1 - 604)'),
              content: TextField(controller: ctl, keyboardType: TextInputType.number),
              actions: [TextButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('اذهب'))],
            ));
    final n = int.tryParse(v ?? '');
    if (n != null && n >= 1 && n <= 604) pc.jumpToPage(n - 1);
  }

  @override
  Widget build(BuildContext c) => pg(
        c,
        'صفحة $cur',
        PageView.builder(
          controller: pc,
          itemCount: 604,
          onPageChanged: (i) {
            setState(() => cur = i + 1);
            S.i.p.setInt('lastPage', i + 1);
          },
          itemBuilder: (_, i) => one(i + 1),
        ),
        a: [
          IconButton(icon: const Icon(Icons.lightbulb_outline_rounded), onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => TafsirPage(cur)))),
          IconButton(icon: const Icon(Icons.record_voice_over_rounded), onPressed: pickReciter),
          IconButton(icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded, color: gold, size: 30), onPressed: togglePlay),
          IconButton(icon: const Icon(Icons.search_rounded), onPressed: goTo),
        ],
      );
}

class Cats extends StatefulWidget {
  const Cats({super.key});
  @override
  State<Cats> createState() => _CatsS();
}

class _CatsS extends State<Cats> {
  String q = '';
  @override
  Widget build(BuildContext c) {
    final ks = sections.keys.where((k) => k.contains(q)).toList();
    return pg(
      c,
      'الأذكار',
      Column(children: [
        Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
                onChanged: (v) => setState(() => q = v),
                decoration: InputDecoration(hintText: 'ابحث...', prefixIcon: const Icon(Icons.search), filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none)))),
        Expanded(
            child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: ks.length,
                itemBuilder: (_, i) => Fx(
                    i < 8 ? i : 0,
                    Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: G(
                            onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => Adhkar(ks[i]))),
                            child: Row(children: [
                              CircleAvatar(backgroundColor: gold.withOpacity(.2), child: Text('${i + 1}')),
                              const SizedBox(width: 12),
                              Expanded(child: Text(ks[i], style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
                              Text('${sections[ks[i]]!.length}', style: const TextStyle(color: gold)),
                            ])))))),
      ]),
    );
  }
}

// ================= أسماء الله =================
class NamesPage extends StatelessWidget {
  const NamesPage({super.key});
  @override
  Widget build(BuildContext context) => pg(
        context,
        'أسماء الله الحسنى',
        GridView.count(
          crossAxisCount: 3,
          padding: const EdgeInsets.all(12),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.3,
          children: [
            for (var i = 0; i < names.length; i++)
              G(
                pad: const EdgeInsets.all(6),
                child: Center(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('${i + 1}', style: const TextStyle(color: gold, fontSize: 12)),
                    Text(names[i], textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  ]),
                ),
              ),
          ],
        ),
      );
}

// ================= المسبحة =================
class Tasbih extends StatefulWidget {
  const Tasbih({super.key});
  @override
  State<Tasbih> createState() => _TasbihState();
}

class _TasbihState extends State<Tasbih> {
  late int c = S.i.n('tasbih', 0);
  double sc = 1;
  void set(int v) {
    setState(() => c = v);
    S.i.p.setInt('tasbih', v);
  }

  @override
  Widget build(BuildContext context) => pg(
        context,
        'المسبحة',
        Center(
          child: GestureDetector(
            onTap: () {
              if (S.i.b('vib', true)) HapticFeedback.mediumImpact();
              set(c + 1);
              setState(() => sc = 1.1);
              Future.delayed(const Duration(milliseconds: 130), () {
                if (mounted) setState(() => sc = 1);
              });
            },
            child: SizedBox(
              width: 280,
              height: 280,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox(width: 280, height: 280, child: TweenAnimationBuilder<double>(tween: Tween(end: (c % 33) / 33), duration: const Duration(milliseconds: 250), builder: (_, v, __) => CircularProgressIndicator(value: v, strokeWidth: 12, color: gold, backgroundColor: Colors.white12))),
                AnimatedScale(scale: sc, duration: const Duration(milliseconds: 130), curve: Curves.easeOutBack, child: Container(
                  width: 230,
                  height: 230,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: const LinearGradient(colors: [green, Color(0xFF0A4D3C)]), boxShadow: [BoxShadow(color: green.withOpacity(.5), blurRadius: 30)]),
                  alignment: Alignment.center,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('$c', style: const TextStyle(fontSize: 70, fontWeight: FontWeight.bold, color: Colors.white)),
                    Text('الدورات: ${c ~/ 33}', style: const TextStyle(color: gold)),
                  ]),
                )),
              ]),
            ),
          ),
        ),
        a: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: () => set(0))],
      );
}

// ================= المواقيت =================
class PrayerPage extends StatelessWidget {
  const PrayerPage({super.key});
  String fmt(DateTime t) {
    t = t.toLocal();
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour >= 12 ? 'م' : 'ص'}';
  }

  @override
  Widget build(BuildContext context) => pg(
        context,
        'مواقيت الصلاة',
        FutureBuilder<Coordinates>(
          future: coords(),
          builder: (_, s) {
            if (s.hasError) return Center(child: Text('${s.error}'));
            if (!s.hasData) return const Center(child: CircularProgressIndicator(color: gold));
            final p = timesFor(s.data!, DateTime.now());
            final rows = {'الفجر': p.fajr, 'الشروق': p.sunrise, 'الظهر': p.dhuhr, 'العصر': p.asr, 'المغرب': p.maghrib, 'العشاء': p.isha};
            final nextK = rows.entries.where((e) => e.value.isAfter(DateTime.now())).map((e) => e.key).firstOrNull;
            return ListView(padding: const EdgeInsets.all(16), children: [
              for (final e in rows.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: G(
                    color: e.key == nextK ? green.withOpacity(.55) : null,
                    child: Row(children: [
                      Expanded(child: Text(e.key, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600))),
                      Text(fmt(e.value), style: const TextStyle(fontSize: 22, color: gold, fontWeight: FontWeight.bold)),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      );
}

// ================= القبلة =================
class QiblaPage extends StatelessWidget {
  const QiblaPage({super.key});
  @override
  Widget build(BuildContext context) => pg(
        context,
        'اتجاه القبلة',
        FutureBuilder<Coordinates>(
          future: coords(),
          builder: (_, s) {
            if (s.hasError) return Center(child: Text('${s.error}'));
            if (!s.hasData) return const Center(child: CircularProgressIndicator(color: gold));
            final q = Qibla(s.data!).direction;
            return StreamBuilder<CompassEvent>(
              stream: FlutterCompass.events,
              builder: (_, e) {
                final h = e.data?.heading;
                if (h == null) return const Center(child: Text('الجهاز لا يدعم البوصلة'));
                final aligned = ((q - h + 540) % 360 - 180).abs() < 3;
                return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Transform.rotate(
                    angle: (q - h) * m.pi / 180,
                    child: Container(
                      width: 260,
                      height: 260,
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: aligned ? Colors.greenAccent : gold, width: 6), color: Colors.white10),
                      child: Column(children: [
                        const SizedBox(height: 14),
                        Icon(Icons.navigation_rounded, size: 90, color: aligned ? Colors.greenAccent : gold),
                        const Spacer(),
                        const Icon(Icons.mosque_rounded, size: 40),
                        const SizedBox(height: 20),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(aligned ? 'أنت في اتجاه القبلة ✅' : 'زاوية القبلة: ${q.toStringAsFixed(1)}°', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                ]);
              },
            );
          },
        ),
      );
}

// ================= الإعدادات =================
class Settings extends StatelessWidget {
  const Settings({super.key});
  String t(int m) => '${(m ~/ 60) % 12 == 0 ? 12 : (m ~/ 60) % 12}:${(m % 60).toString().padLeft(2, '0')} ${m ~/ 60 >= 12 ? 'م' : 'ص'}';

  Future<void> pick(BuildContext c, String k, int d) async {
    final cur = S.i.n(k, d);
    final x = await showTimePicker(context: c, initialTime: TimeOfDay(hour: cur ~/ 60, minute: cur % 60));
    if (x != null) {
      S.i.set(k, x.hour * 60 + x.minute);
      reschedule();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: S.i,
        builder: (c, _) {
          final s = S.i;
          return pg(c, 'الإعدادات', ListView(padding: const EdgeInsets.all(12), children: [
            G(child: Column(children: [
              SwitchListTile(title: const Text('الوضع الداكن'), value: s.b('dark', true), onChanged: (v) => s.set('dark', v)),
              SwitchListTile(title: const Text('الاهتزاز عند العدّ'), value: s.b('vib', true), onChanged: (v) => s.set('vib', v)),
              ListTile(title: Text('حجم الخط: ${s.f('fs', 22).round()}')),
              Slider(min: 16, max: 36, divisions: 20, value: s.f('fs', 22), onChanged: (v) => s.set('fs', v)),
              Text('بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ', style: TextStyle(fontSize: s.f('fs', 22), color: gold)),
            ])),
            const SizedBox(height: 12),
            G(child: Column(children: [
              SwitchListTile(title: const Text('تذكير أذكار الصباح'), value: s.b('morning', true), onChanged: (v) { s.set('morning', v); reschedule(); }),
              ListTile(title: const Text('وقت أذكار الصباح'), trailing: Text(t(s.n('mTime', 360))), onTap: () => pick(c, 'mTime', 360)),
              SwitchListTile(title: const Text('تذكير أذكار المساء'), value: s.b('evening', true), onChanged: (v) { s.set('evening', v); reschedule(); }),
              ListTile(title: const Text('وقت أذكار المساء'), trailing: Text(t(s.n('eTime', 1020))), onTap: () => pick(c, 'eTime', 1020)),
              SwitchListTile(title: const Text('إشعارات أوقات الصلاة'), subtitle: const Text('افتح صفحة المواقيت مرة لتحديد موقعك'), value: s.b('adhan', true), onChanged: (v) { s.set('adhan', v); reschedule(); }),
              SwitchListTile(title: const Text('تذكير تأكيد الصلاة (زر "صليت")'), value: s.b('remind', true), onChanged: (v) { s.set('remind', v); reschedule(); }),
              ListTile(
                title: const Text('طريقة حساب المواقيت'),
                trailing: DropdownButton<int>(
                  value: s.n('method', 0),
                  items: [for (var i = 0; i < methods.length; i++) DropdownMenuItem(value: i, child: Text(methods.keys.elementAt(i)))],
                  onChanged: (v) { s.set('method', v!); reschedule(); },
                ),
              ),
            ])),
            const SizedBox(height: 12),
            const Ready(),
            const SizedBox(height: 12),
            if (Platform.isAndroid) const SoundPicker(),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () async {
                String r;
                try {
                  await testAdhan();
                  r = await diag();
                } catch (e) {
                  r = 'خطأ: $e';
                }
                if (c.mounted) {
                  showDialog(context: c, builder: (_) => AlertDialog(title: const Text('نتيجة الجدولة'), content: Text('$r\n\nاقفل التطبيق تمامًا وانتظر 15 ثانية.')));
                }
              },
              icon: const Icon(Icons.notifications_active),
              label: const Text('تجربة الأذان بعد 15 ثانية'),
            ),
            if (Platform.isAndroid) const SizedBox(height: 12),
            if (Platform.isAndroid)
              FilledButton.tonalIcon(
              onPressed: () => checkUpdate(c),
              icon: const Icon(Icons.system_update),
              label: Text('البحث عن تحديث (الإصدار $kBuild)'),
            ),
            const SizedBox(height: 24),
          ]));
        },
      );
}

class Ready extends StatefulWidget {
  const Ready({super.key});
  @override
  State<Ready> createState() => _RS();
}

class _RS extends State<Ready> with WidgetsBindingObserver {
  Map<String, bool> st = {};
  String brand = '';
  final items = <String, Permission>{
    'الإشعارات': Permission.notification,
    if (Platform.isAndroid) 'المنبهات الدقيقة': Permission.scheduleExactAlarm,
    if (Platform.isAndroid) 'تجاهل توفير البطارية': Permission.ignoreBatteryOptimizations,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
    adhanCh.invokeMethod<String>('brand').then((b) {
      if (mounted) setState(() => brand = b ?? '');
    }, onError: (_) {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    final m = <String, bool>{};
    for (final e in items.entries) {
      try {
        m[e.key] = await e.value.isGranted;
      } catch (_) {
        m[e.key] = false;
      }
    }
    if (mounted) setState(() => st = m);
  }

  @override
  Widget build(BuildContext c) => G(
          child: Column(children: [
        const ListTile(title: Text('جاهزية الأذان في الخلفية')),
        for (final e in items.entries)
          ListTile(
            leading: Icon(st[e.key] == true ? Icons.check_circle : Icons.error_outline, color: st[e.key] == true ? Colors.green : Colors.orange),
            title: Text(e.key),
            trailing: st[e.key] == true
                ? null
                : TextButton(
                    onPressed: () async {
                      await e.value.request();
                      await load();
                      if (st[e.key] != true) await openAppSettings();
                      reschedule();
                    },
                    child: const Text('تفعيل')),
          ),
        if (Platform.isAndroid)
          ListTile(
          leading: const Icon(Icons.settings_applications),
          title: const Text('التشغيل التلقائي والبطارية'),
          subtitle: Text(tip(brand)),
          onTap: () async {
            try {
              await adhanCh.invokeMethod('oem');
            } catch (_) {
              openAppSettings();
            }
          },
        ),
      ]));
}

String tip(String b) {
  final m = b.toLowerCase();
  bool has(List<String> k) => k.any(m.contains);
  if (has(['honor', 'huawei'])) return 'هونر/هواوي: البطارية ← تشغيل التطبيقات ← مسلم ← إدارة يدوية وفعّل الثلاثة، وقفل التطبيق في الأخيرة';
  if (has(['xiaomi', 'redmi', 'poco'])) return 'شاومي: الأمان ← التشغيل التلقائي فعّله، والبطارية ← بدون قيود، وقفل التطبيق في الأخيرة';
  if (has(['oppo', 'realme', 'oneplus'])) return 'أوبو/ريلمي/ون بلس: البطارية ← السماح بالنشاط في الخلفية، وفعّل التشغيل التلقائي';
  if (has(['vivo', 'iqoo'])) return 'فيفو: إدارة التطبيقات ← التشغيل التلقائي، والبطارية ← السماح بالنشاط في الخلفية';
  if (has(['samsung'])) return 'سامسونج: البطارية ← حدود الاستخدام في الخلفية ← أزل مسلم من التطبيقات النائمة، واجعل البطارية غير مقيدة';
  if (has(['infinix', 'tecno', 'itel'])) return 'إنفينيكس/تكنو: مدير الهاتف ← التشغيل التلقائي، وقفل التطبيق في الأخيرة، والبطارية بدون قيود';
  return 'فعّل التشغيل التلقائي إن وُجد، واجعل البطارية "بدون قيود"، وقفل التطبيق في الأخيرة';
}

const hMonths = ['محرم', 'صفر', 'ربيع الأول', 'ربيع الآخر', 'جمادى الأولى', 'جمادى الآخرة', 'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة'];

String hijriNow() {
  final n = DateTime.now();
  final jd = DateTime.utc(n.year, n.month, n.day).millisecondsSinceEpoch ~/ 86400000 + 2440588;
  var l = jd - 1948440 + 10632;
  final nn = (l - 1) ~/ 10631;
  l = l - 10631 * nn + 354;
  final j = ((10985 - l) ~/ 5316) * ((50 * l) ~/ 17719) + (l ~/ 5670) * ((43 * l) ~/ 15238);
  l = l - ((30 - j) ~/ 15) * ((17719 * j) ~/ 50) - (j ~/ 16) * ((15238 * j) ~/ 43) + 29;
  final m = (24 * l) ~/ 709;
  final d = l - (709 * m) ~/ 24;
  final y = 30 * nn + j - 30;
  return '$d ${hMonths[m - 1]} $y هـ (تقريبي)';
}

class NextPrayer extends StatefulWidget {
  const NextPrayer({super.key});
  @override
  State<NextPrayer> createState() => _NPS();
}

class _NPS extends State<NextPrayer> {
  Timer? tm;
  String name = '';
  Duration left = Duration.zero;
  double frac = 0;

  void calc() {
    final c = Coordinates(S.i.p.getDouble('lat') ?? 30.0444, S.i.p.getDouble('lng') ?? 31.2357);
    final now = DateTime.now();
    final list = <MapEntry<String, DateTime>>[];
    for (var k = -1; k <= 1; k++) {
      final tt = timesFor(c, DateTime(now.year, now.month, now.day + k));
      for (final e in {'الفجر': tt.fajr, 'الظهر': tt.dhuhr, 'العصر': tt.asr, 'المغرب': tt.maghrib, 'العشاء': tt.isha}.entries) {
        list.add(MapEntry(e.key, e.value.toLocal()));
      }
    }
    list.sort((a, b) => a.value.compareTo(b.value));
    final nx = list.firstWhere((e) => e.value.isAfter(now));
    final pv = list.lastWhere((e) => !e.value.isAfter(now));
    name = nx.key;
    left = nx.value.difference(now);
    frac = (now.difference(pv.value).inSeconds / nx.value.difference(pv.value).inSeconds).clamp(0.0, 1.0).toDouble();
  }

  @override
  void initState() {
    super.initState();
    calc();
    tm = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(calc);
    });
  }

  @override
  void dispose() {
    tm?.cancel();
    super.dispose();
  }

  String two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext c) => Fx(
      1,
      G(
          child: Row(children: [
        SizedBox(
            width: 74,
            height: 74,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox(width: 74, height: 74, child: CircularProgressIndicator(value: frac, strokeWidth: 6, color: gold, backgroundColor: Colors.white12)),
              const Icon(Icons.access_time_filled_rounded, color: gold),
            ])),
        const SizedBox(width: 16),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('الصلاة القادمة: $name', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text('${two(left.inHours)}:${two(left.inMinutes % 60)}:${two(left.inSeconds % 60)}', style: const TextStyle(fontSize: 30, color: gold, fontWeight: FontWeight.bold, letterSpacing: 2)),
        ])),
      ])));
}

class ZakatPage extends StatefulWidget {
  const ZakatPage({super.key});
  @override
  State<ZakatPage> createState() => _ZS();
}

class _ZS extends State<ZakatPage> {
  final cashC = TextEditingController(), goldC = TextEditingController(), priceC = TextEditingController();
  double v(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '.')) ?? 0;

  Widget f(String l, TextEditingController k) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
          controller: k,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: l, filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none))));

  @override
  Widget build(BuildContext c) {
    final p = v(priceC), total = v(cashC) + v(goldC) * p, nisab = 85 * p;
    final due = p > 0 && total >= nisab;
    return pg(
        c,
        'حاسبة الزكاة',
        ListView(padding: const EdgeInsets.all(16), children: [
          f('المال النقدي والمدخرات', cashC),
          f('الذهب بالجرام (عيار 24)', goldC),
          f('سعر جرام الذهب عيار 24', priceC),
          G(
              child: Column(children: [
            Text('إجمالي المال: ${total.toStringAsFixed(2)}', style: const TextStyle(fontSize: 18)),
            Text('النصاب (85 جرام ذهب): ${nisab.toStringAsFixed(2)}', style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 10),
            Text(p <= 0 ? 'أدخل سعر الجرام' : due ? 'الزكاة الواجبة: ${(total * .025).toStringAsFixed(2)}' : 'لم يبلغ النصاب', style: const TextStyle(fontSize: 24, color: gold, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            const Text('الزكاة 2.5% بعد مرور حول هجري كامل على المال. حاسبة تقريبية، راجع أهل العلم عند الحاجة.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13)),
          ])),
        ]));
  }
}

const soundNames = {
  'athan_makkah': 'أذان مكة المكرمة',
  'athan_mishary_alafasi': 'أذان مشاري العفاسي',
  'athan_abed_albase6': 'أذان عبد الباسط عبد الصمد',
  'athan_mohammad_almenshawy': 'أذان محمد صديق المنشاوي',
  'athan_mohammad_ref3at': 'أذان محمد رفعت',
  'athan_nasser_alqatami': 'أذان ناصر القطامي',
  'athan_mansoor_az_zahrani': 'أذان منصور الزهراني',
  'athan_al_fajer_malek_chebae': 'أذان الفجر — مالك شعبان',
};

const prayerNames = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
String dayKey(DateTime d) => d.toString().substring(0, 10);
int nidOf(DateTime d, int k) => DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(2024)).inDays * 10 + k + 100000;

Future<void> cancelReminders(DateTime d, int k) async {
  final nid = nidOf(d, k);
  try {
    await np.cancel(nid);
    for (var r = 0; r < 4; r++) {
      await np.cancel(1000000 + (nid - 100000) * 4 + r);
    }
  } catch (_) {}
}

@pragma('vm:entry-point')
Future<void> notifTap(NotificationResponse r) async {
  if (r.actionId != 'prayed') return;
  final p = (r.payload ?? '').split('|');
  if (p.length < 3) return;
  final sp = await SharedPreferences.getInstance();
  await sp.reload();
  final key = 'pray_${p[0]}';
  await sp.setInt(key, (sp.getInt(key) ?? 0) | (1 << (int.tryParse(p[1]) ?? 0)));
  final nid = int.tryParse(p[2]) ?? 0;
  final n = FlutterLocalNotificationsPlugin();
  for (var i = 0; i < 4; i++) {
    await n.cancel(1000000 + (nid - 100000) * 4 + i);
  }
  S.i.bump();
}

class PrayersPage extends StatefulWidget {
  const PrayersPage({super.key});
  @override
  State<PrayersPage> createState() => _PPS();
}

class _PPS extends State<PrayersPage> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) refresh();
  }

  void refresh() => S.i.p.reload().then((_) {
        if (mounted) setState(() {});
      });

  int mask(DateTime d) => S.i.p.getInt('pray_${dayKey(d)}') ?? 0;
  int count(int m) => List.generate(5, (i) => (m >> i) & 1).fold(0, (a, b) => a + b);

  Future<void> toggle(int k) async {
    final d = DateTime.now();
    final m = mask(d) ^ (1 << k);
    await S.i.p.setInt('pray_${dayKey(d)}', m);
    if (((m >> k) & 1) == 1) {
      if (S.i.b('vib', true)) HapticFeedback.mediumImpact();
      await cancelReminders(d, k);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext c) {
    final now = DateTime.now();
    final m = mask(now), n = count(m);
    return pg(
        c,
        'صلواتي',
        ListView(padding: const EdgeInsets.all(16), children: [
          Fx(
              0,
              G(
                  child: Row(children: [
                SizedBox(
                    width: 80,
                    height: 80,
                    child: Stack(alignment: Alignment.center, children: [
                      TweenAnimationBuilder<double>(
                          tween: Tween(end: n / 5),
                          duration: const Duration(milliseconds: 500),
                          builder: (_, v, __) => SizedBox(width: 80, height: 80, child: CircularProgressIndicator(value: v, strokeWidth: 8, color: gold, backgroundColor: Colors.white12))),
                      Text('$n/5', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    ])),
                const SizedBox(width: 16),
                Expanded(child: Text(n == 5 ? 'أتممت صلوات اليوم، تقبّل الله منك 🤍' : 'اضغط على كل صلاة بعد أن تؤديها لتأكيدها', style: const TextStyle(fontSize: 17))),
              ]))),
          const SizedBox(height: 12),
          for (var k = 0; k < 5; k++)
            Fx(
                k + 1,
                Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: G(
                        color: ((m >> k) & 1) == 1 ? green.withOpacity(.35) : null,
                        onTap: () => toggle(k),
                        child: Row(children: [
                          Expanded(child: Text(prayerNames[k], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600))),
                          AnimatedSwitcher(
                              duration: const Duration(milliseconds: 250),
                              transitionBuilder: (w, a) => ScaleTransition(scale: a, child: w),
                              child: ((m >> k) & 1) == 1
                                  ? const Icon(Icons.check_circle_rounded, key: ValueKey(1), color: gold, size: 34)
                                  : const Icon(Icons.radio_button_unchecked, key: ValueKey(0), size: 34)),
                        ])))),
          const SizedBox(height: 8),
          G(
              child: Column(children: [
            const Text('آخر 7 أيام'),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (var i = 6; i >= 0; i--)
                Column(children: [
                  Text('${count(mask(now.subtract(Duration(days: i))))}', style: const TextStyle(color: gold, fontWeight: FontWeight.bold, fontSize: 18)),
                  Text('${now.subtract(Duration(days: i)).day}', style: const TextStyle(fontSize: 12)),
                ]),
            ]),
          ])),
        ]));
  }
}

// ================= بيانات التفسير والحديث =================
Map<String, dynamic>? _tafsir;
Future<Map<String, dynamic>> tafsirDb() async {
  if (_tafsir != null) return _tafsir!;
  try {
    _tafsir = jsonDecode(await rootBundle.loadString('assets/data/tafsir.json')) as Map<String, dynamic>;
  } catch (_) {
    _tafsir = {};
  }
  return _tafsir!;
}

Future<List<dynamic>> hadithDb(String name) async {
  try {
    return jsonDecode(await rootBundle.loadString('assets/data/hadith_$name.json')) as List<dynamic>;
  } catch (_) {
    return [];
  }
}

String strip(String s) => s.replaceAll(RegExp('[\u064B-\u065F\u0670\u0640]'), '');

Future<void> showTafsir(BuildContext c, int s, int v) async {
  final db = await tafsirDb();
  if (!c.mounted) return;
  showDialog(
      context: c,
      builder: (d) => AlertDialog(
            title: Text('تفسير ${quran.getSurahNameArabic(s)} آية $v'),
            content: SingleChildScrollView(child: Text(db['$s:$v']?.toString() ?? 'بيانات التفسير غير متاحة', style: const TextStyle(fontSize: 17, height: 1.8))),
            actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('إغلاق'))],
          ));
}

void showHadith(BuildContext c, String book, dynamic h) => showDialog(
    context: c,
    builder: (d) => AlertDialog(
          title: Text('$book — ${h[0]}'),
          content: SingleChildScrollView(child: SelectableText('${h[1]}', style: const TextStyle(fontSize: 19, height: 2))),
          actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('إغلاق'))],
        ));

int dayNo() {
  final n = DateTime.now();
  return DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(2024)).inDays;
}

(int, int) ayahOfIndex(int i) {
  for (var s = 1; s <= 114; s++) {
    final n = quran.getVerseCount(s);
    if (i < n) return (s, i + 1);
    i -= n;
  }
  return (1, 1);
}

class DailyAyah extends StatelessWidget {
  const DailyAyah({super.key});
  @override
  Widget build(BuildContext c) {
    final (s, v) = ayahOfIndex((dayNo() * 997 + 123) % 6236);
    return Fx(
        2,
        G(
            child: Column(children: [
          const Text('آية اليوم', style: TextStyle(color: gold, fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          Text(quran.getVerse(s, v, verseEndSymbol: true), textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'QuranFont', fontSize: 24, height: 2)),
          Text('سورة ${quran.getSurahNameArabic(s)} — آية $v', style: const TextStyle(fontSize: 13)),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            TextButton.icon(onPressed: () => showTafsir(c, s, v), icon: const Icon(Icons.lightbulb_outline), label: const Text('التفسير')),
            TextButton.icon(
                onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => MushafPage(quran.getPageNumber(s, v)))),
                icon: const Icon(Icons.menu_book),
                label: const Text('في المصحف')),
          ]),
        ])));
  }
}

class DailyHadith extends StatelessWidget {
  const DailyHadith({super.key});
  @override
  Widget build(BuildContext c) => FutureBuilder<List<dynamic>>(
      future: hadithDb('nawawi'),
      builder: (_, sn) {
        final l = sn.data ?? [];
        if (l.isEmpty) return const SizedBox.shrink();
        final h = l[dayNo() % l.length];
        return Fx(
            3,
            G(
                onTap: () => showHadith(c, 'الأربعون النووية', h),
                child: Column(children: [
                  const Text('حديث اليوم', style: TextStyle(color: gold, fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 8),
                  Text('${h[1]}', maxLines: 6, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, height: 1.9)),
                  const SizedBox(height: 4),
                  Text('الأربعون النووية — حديث ${h[0]}', style: const TextStyle(fontSize: 13)),
                ])));
      });
}

// ================= تفسير القرآن =================
class TafsirPage extends StatefulWidget {
  final int page;
  const TafsirPage(this.page, {super.key});
  @override
  State<TafsirPage> createState() => _TFS();
}

class _TFS extends State<TafsirPage> {
  late int cp = widget.page;
  Map<String, dynamic>? db;

  @override
  void initState() {
    super.initState();
    tafsirDb().then((d) {
      if (mounted) setState(() => db = d);
    });
  }

  @override
  Widget build(BuildContext c) {
    final d = db;
    Widget body;
    if (d == null) {
      body = const Center(child: CircularProgressIndicator(color: gold));
    } else if (d.isEmpty) {
      body = const Center(child: Text('بيانات التفسير غير متاحة في هذه النسخة'));
    } else {
      final kids = <Widget>[
        const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('التفسير الميسر — مجمع الملك فهد لطباعة المصحف الشريف', textAlign: TextAlign.center, style: TextStyle(fontSize: 12))),
      ];
      for (final p in quran.getPageData(cp)) {
        final s = p['surah'] as int, a = p['start'] as int, b = p['end'] as int;
        for (var v = a; v <= b; v++) {
          kids.add(Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: G(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(quran.getVerse(s, v, verseEndSymbol: true), style: const TextStyle(fontFamily: 'QuranFont', fontSize: 24, height: 2)),
                Text('سورة ${quran.getSurahNameArabic(s)} — آية $v', style: const TextStyle(color: gold, fontSize: 13)),
                const Divider(),
                Text(d['$s:$v']?.toString() ?? '', style: const TextStyle(fontSize: 17, height: 1.8)),
              ]))));
        }
      }
      body = ListView(padding: const EdgeInsets.all(12), children: kids);
    }
    return pg(c, 'تفسير صفحة $cp', body, a: [
      IconButton(icon: const Icon(Icons.chevron_right_rounded), onPressed: cp > 1 ? () => setState(() => cp--) : null),
      IconButton(icon: const Icon(Icons.chevron_left_rounded), onPressed: cp < 604 ? () => setState(() => cp++) : null),
    ]);
  }
}

// ================= ورد اليوم =================
class WirdPage extends StatefulWidget {
  const WirdPage({super.key});
  @override
  State<WirdPage> createState() => _WS();
}

class _WS extends State<WirdPage> {
  int get days => S.i.n('wirdDays', 30);
  DateTime get start {
    var s = S.i.p.getString('wirdStart');
    if (s == null) {
      s = dayKey(DateTime.now());
      S.i.p.setString('wirdStart', s);
    }
    return DateTime.parse(s);
  }

  int get ppd => (604 / days).ceil();
  int get idx {
    final n = DateTime.now(), st = start;
    return DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(st.year, st.month, st.day)).inDays;
  }

  bool doneOn(DateTime d) => S.i.b('wird_${dayKey(d)}', false);

  @override
  Widget build(BuildContext c) {
    final k = idx % days, a = k * ppd + 1, b = m.min(604, a + ppd - 1);
    final now = DateTime.now(), done = doneOn(now);
    var streak = 0;
    for (var i = done ? 0 : 1; i < 60; i++) {
      if (doneOn(now.subtract(Duration(days: i)))) {
        streak++;
      } else {
        break;
      }
    }
    return pg(
        c,
        'ورد اليوم',
        ListView(padding: const EdgeInsets.all(16), children: [
          Fx(
              0,
              G(
                  child: Column(children: [
                Row(children: [
                  SizedBox(
                      width: 84,
                      height: 84,
                      child: Stack(alignment: Alignment.center, children: [
                        TweenAnimationBuilder<double>(
                            tween: Tween(end: (k + 1) / days),
                            duration: const Duration(milliseconds: 600),
                            builder: (_, v, __) => SizedBox(width: 84, height: 84, child: CircularProgressIndicator(value: v, strokeWidth: 8, color: gold, backgroundColor: Colors.white12))),
                        Text('${k + 1}/$days', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ])),
                  const SizedBox(width: 16),
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('ورد اليوم', style: TextStyle(color: gold, fontSize: 16)),
                    Text(a == b ? 'صفحة $a' : 'من صفحة $a إلى $b', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                    Text('ختمة كل $days يوم — $ppd صفحة يوميًا', style: const TextStyle(fontSize: 13)),
                  ])),
                ]),
                const SizedBox(height: 14),
                Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                  FilledButton.icon(onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => MushafPage(a))), icon: const Icon(Icons.menu_book_rounded), label: const Text('ابدأ القراءة')),
                  FilledButton.tonalIcon(onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => TafsirPage(a))), icon: const Icon(Icons.lightbulb_outline), label: const Text('تفسير الورد')),
                ]),
              ]))),
          const SizedBox(height: 12),
          Fx(
              1,
              G(
                  color: done ? green.withOpacity(.35) : null,
                  onTap: () {
                    S.i.set('wird_${dayKey(now)}', !done);
                    setState(() {});
                  },
                  child: Row(children: [
                    Expanded(child: Text(done ? 'تم ورد اليوم، بارك الله فيك 🤍' : 'اضغط هنا بعد أن تنتهي من ورد اليوم', style: const TextStyle(fontSize: 18))),
                    Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked, color: gold, size: 34),
                  ]))),
          const SizedBox(height: 12),
          G(
              child: Column(children: [
            Text('أيام متتالية: $streak', style: const TextStyle(fontSize: 18, color: gold, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('مدة الختمة:'),
              DropdownButton<int>(
                  value: [7, 10, 15, 20, 30, 60].contains(days) ? days : 30,
                  items: [for (final d in [7, 10, 15, 20, 30, 60]) DropdownMenuItem(value: d, child: Text('$d يوم'))],
                  onChanged: (v) {
                    S.i.set('wirdDays', v!);
                    S.i.set('wirdStart', dayKey(DateTime.now()));
                    setState(() {});
                  }),
            ]),
          ])),
        ]));
  }
}

// ================= قصص الأنبياء =================
const stories = <(String, String)>[
  ('آدم عليه السلام', 'خلق الله آدم من طين وأسجد له الملائكة تكريمًا، فسجدوا إلا إبليس استكبر فطُرد من رحمة الله. أسكن الله آدم وزوجه الجنة ونهاهما عن الأكل من شجرة معينة، فوسوس لهما الشيطان فأكلا، ثم تابا فتاب الله عليهما وأهبطهما إلى الأرض.\n\n(البقرة 30–39، الأعراف 11–25)'),
  ('إدريس عليه السلام', 'ذكره الله في القرآن بأنه كان صدّيقًا نبيًّا، ورفعه الله مكانًا عليًّا.\n\n(مريم 56–57)'),
  ('نوح عليه السلام', 'دعا قومه إلى عبادة الله وحده ألف سنة إلا خمسين عامًا فلم يؤمن معه إلا قليل. أمره الله ببناء السفينة وسخر منه قومه، ثم جاء الطوفان فنجا نوح ومن آمن معه، وأُغرق الكافرون.\n\n(هود 25–49، العنكبوت 14، سورة نوح)'),
  ('هود عليه السلام', 'أُرسل إلى قوم عاد الذين أعطاهم الله قوة وبسطة في الخلق فاغتروا بها وكذّبوه، فأهلكهم الله بريح صرصر عاتية، ونجّى هودًا والذين آمنوا معه.\n\n(الأعراف 65–72، هود 50–60، الحاقة 6–8)'),
  ('صالح عليه السلام', 'أُرسل إلى ثمود، فطلبوا آية، فأخرج الله لهم الناقة، وأمرهم ألا يمسوها بسوء، لكنهم عقروها فأخذتهم الصيحة فأصبحوا في ديارهم جاثمين.\n\n(الأعراف 73–79، هود 61–68)'),
  ('إبراهيم عليه السلام', 'دعا أباه وقومه إلى ترك الأصنام وحطّم أصنامهم، فألقوه في النار فجعلها الله بردًا وسلامًا عليه. رزقه الله إسماعيل وإسحاق، وبنى هو وابنه إسماعيل الكعبة، وابتُلي بذبح ابنه ففداه الله بذبح عظيم.\n\n(الأنبياء 51–73، الصافات 99–113، البقرة 124–131)'),
  ('لوط عليه السلام', 'أُرسل إلى قومه الذين كانوا يأتون فاحشة لم يسبقهم بها أحد من العالمين، فأصروا وكذّبوه، فنجّاه الله وأهله إلا امرأته، وأمطر على قومه حجارة من سجّيل.\n\n(الأعراف 80–84، هود 69–83)'),
  ('إسماعيل عليه السلام', 'ابن إبراهيم عليهما السلام، وصفه الله بأنه كان صادق الوعد. شارك أباه في رفع قواعد البيت، وحين رأى أبوه في المنام أنه يذبحه قال: يا أبت افعل ما تؤمر ستجدني إن شاء الله من الصابرين.\n\n(الصافات 100–111، البقرة 127، مريم 54)'),
  ('إسحاق ويعقوب عليهما السلام', 'بشّرت الملائكة إبراهيم وزوجه بإسحاق ومن وراء إسحاق يعقوب. وأوصى يعقوب أبناءه عند موته بعبادة الله وحده، فقالوا: نعبد إلهك وإله آبائك إبراهيم وإسماعيل وإسحاق إلهًا واحدًا.\n\n(هود 71، البقرة 132–133)'),
  ('يوسف عليه السلام', 'رأى في منامه أحد عشر كوكبًا والشمس والقمر له ساجدين، فحسده إخوته وألقوه في الجب، فالتقطته قافلة وبيع في مصر. راودته امرأة العزيز فاستعصم فسُجن ظلمًا، ثم فسّر رؤيا الملك فجعله على خزائن الأرض، وجمع الله شمله بأهله وعفا عن إخوته.\n\n(سورة يوسف)'),
  ('أيوب عليه السلام', 'ابتلاه الله في جسده وماله وأهله فصبر، ونادى ربه: أني مسّني الضر وأنت أرحم الراحمين، فاستجاب له وكشف ضره وآتاه أهله ومثلهم معهم رحمة منه.\n\n(الأنبياء 83–84، ص 41–44)'),
  ('شعيب عليه السلام', 'أُرسل إلى أهل مدين وكانوا يطففون الكيل والميزان، فدعاهم إلى عبادة الله والعدل في المعاملة، فكذّبوه فأخذتهم الرجفة فأصبحوا في دارهم جاثمين.\n\n(الأعراف 85–93، هود 84–95)'),
  ('موسى عليه السلام', 'وُلد في زمن فرعون الذي كان يذبّح أبناء بني إسرائيل، فألقته أمه في اليم بوحي من الله فالتقطه آل فرعون ورُبّي في قصره. خرج إلى مدين وتزوج، وفي طريق عودته كلّمه ربه عند الطور وأرسله إلى فرعون بآيات منها العصا واليد، فكذّب فرعون، فنجّى الله موسى وقومه وفلق لهم البحر وأغرق فرعون وجنوده.\n\n(طه 9–98، القصص 3–43، الشعراء 10–68)'),
  ('هارون عليه السلام', 'أخو موسى، سأل موسى ربه أن يجعله وزيرًا له يشدّ به أزره فأجاب الله دعاءه، وبقي في بني إسرائيل حين ذهب موسى لميقات ربه، ونهاهم عن عبادة العجل.\n\n(طه 25–36 و90–94)'),
  ('داود عليه السلام', 'آتاه الله الملك والحكمة وفصل الخطاب، وألان له الحديد، وسخّر معه الجبال والطير تسبّح، وقتل جالوت، وآتاه الزبور.\n\n(ص 17–26، سبأ 10–11، البقرة 251)'),
  ('سليمان عليه السلام', 'ورث النبوة عن أبيه داود، وسخّر الله له الريح والجن والطير، وعلّمه منطق الطير. ومن قصته النملة التي نبّهت قومها، وقصته مع ملكة سبأ التي أسلمت معه لله رب العالمين.\n\n(النمل 15–44، ص 30–40)'),
  ('يونس عليه السلام', 'أُرسل إلى أهل نينوى فذهب مغاضبًا قبل أن يُؤذن له، فركب السفينة وأُلقي في البحر فالتقمه الحوت، فنادى في الظلمات: لا إله إلا أنت سبحانك إني كنت من الظالمين، فنجّاه الله، وآمن قومه.\n\n(الأنبياء 87–88، الصافات 139–148)'),
  ('زكريا ويحيى عليهما السلام', 'نادى زكريا ربه نداءً خفيًّا وطلب ولدًا يرثه، فبشّره الله بيحيى، وآتاه الحكم صبيًّا، وكان برًّا بوالديه تقيًّا ولم يكن جبّارًا عصيًّا.\n\n(مريم 2–15، آل عمران 38–41)'),
  ('عيسى عليه السلام', 'وُلد من مريم العذراء بكلمة من الله دون أب، وتكلّم في المهد، وأيّده الله بالمعجزات بإذنه: يُبرئ الأكمه والأبرص ويُحيي الموتى. دعا بني إسرائيل إلى عبادة الله وحده، وبشّر بنبي يأتي من بعده اسمه أحمد، ورفعه الله إليه.\n\n(آل عمران 45–59، مريم 16–36، المائدة 110–118، الصف 6)'),
  ('محمد ﷺ', 'خاتم الأنبياء والمرسلين، وُلد في مكة، ونزل عليه الوحي في غار حراء: اقرأ باسم ربك الذي خلق. دعا إلى التوحيد وصبر على الأذى، وهاجر إلى المدينة، وختم الله به الرسالات وأنزل عليه القرآن هدى للعالمين.\n\n(العلق 1–5، الأحزاب 40، الأنبياء 107)'),
];

class StoriesPage extends StatelessWidget {
  const StoriesPage({super.key});
  @override
  Widget build(BuildContext c) => pg(
      c,
      'قصص الأنبياء',
      ListView(padding: const EdgeInsets.all(12), children: [
        const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('ملخصات من القرآن الكريم، وللتفصيل اقرأ السور المذكورة', textAlign: TextAlign.center, style: TextStyle(fontSize: 13))),
        for (var i = 0; i < stories.length; i++)
          Fx(
              i < 8 ? i : 0,
              Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: G(
                      onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => StoryPage(stories[i].$1, stories[i].$2))),
                      child: Row(children: [
                        CircleAvatar(backgroundColor: gold.withOpacity(.2), child: Text('${i + 1}')),
                        const SizedBox(width: 12),
                        Expanded(child: Text(stories[i].$1, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600))),
                      ])))),
      ]));
}

class StoryPage extends StatelessWidget {
  final String name, text;
  const StoryPage(this.name, this.text, {super.key});
  @override
  Widget build(BuildContext c) => pg(c, name, ListView(padding: const EdgeInsets.all(16), children: [G(child: SelectableText(text, style: TextStyle(fontSize: S.i.f('fs', 22) - 2, height: 2.1)))]));
}

// ================= الأحاديث =================
class HadithPage extends StatefulWidget {
  const HadithPage({super.key});
  @override
  State<HadithPage> createState() => _HS();
}

class _HS extends State<HadithPage> {
  static const books = {'nawawi': 'الأربعون النووية', 'qudsi': 'الأحاديث القدسية', 'bukhari': 'صحيح البخاري', 'muslim': 'صحيح مسلم'};
  String book = 'nawawi', q = '';
  List<dynamic> all = [];
  List<String> norm = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    final l = (await hadithDb(book)).where((e) => (e[1] as String).isNotEmpty).toList();
    final nm = l.map((e) => strip(e[1] as String)).toList();
    if (mounted) {
      setState(() {
        all = l;
        norm = nm;
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext c) {
    final qq = strip(q.trim());
    final idx = <int>[for (var i = 0; i < all.length; i++) if (qq.isEmpty || norm[i].contains(qq) || '${all[i][0]}' == qq) i];
    return pg(
        c,
        'الأحاديث الشريفة',
        Column(children: [
          SizedBox(
              height: 50,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
                for (final e in books.entries)
                  Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                      child: ChoiceChip(
                          label: Text(e.value),
                          selected: book == e.key,
                          onSelected: (_) {
                            book = e.key;
                            q = '';
                            load();
                          })),
              ])),
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: TextField(
                  onChanged: (v) => setState(() => q = v),
                  decoration: InputDecoration(hintText: 'ابحث في النص أو برقم الحديث...', prefixIcon: const Icon(Icons.search), filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none)))),
          Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator(color: gold))
                  : all.isEmpty
                      ? const Center(child: Text('بيانات الأحاديث غير متاحة في هذه النسخة'))
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: idx.length,
                          itemBuilder: (_, i) {
                            final h = all[idx[i]];
                            return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: G(
                                    onTap: () => showHadith(c, books[book]!, h),
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text('حديث ${h[0]}', style: const TextStyle(color: gold, fontSize: 13)),
                                      const SizedBox(height: 4),
                                      Text('${h[1]}', maxLines: 5, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, height: 1.9)),
                                    ])));
                          })),
        ]));
  }
}

// ================= تعليم الأطفال =================
const repOpts = [1, 3, 5, 10];

String memOf(int s) => (S.i.p.getString('mem_$s') ?? '').padRight(quran.getVerseCount(s), '0');

class KidsPage extends StatefulWidget {
  const KidsPage({super.key});
  @override
  State<KidsPage> createState() => _KP();
}

class _KP extends State<KidsPage> {
  @override
  Widget build(BuildContext c) {
    final ids = [1, ...List.generate(37, (i) => 114 - i)];
    return pg(
        c,
        'تعليم الأطفال',
        ListView(padding: const EdgeInsets.all(12), children: [
          Fx(0, const G(child: Text('اسمع الآية ثم كرّرها خلف القارئ، واضغط النجمة ⭐ عندما تحفظها', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, height: 1.8)))),
          const SizedBox(height: 10),
          for (var i = 0; i < ids.length; i++)
            Fx(
                i < 8 ? i + 1 : 0,
                Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: G(
                        onTap: () async {
                          await Navigator.push(c, MaterialPageRoute(builder: (_) => KidsSurah(ids[i])));
                          if (mounted) setState(() {});
                        },
                        child: Row(children: [
                          CircleAvatar(backgroundColor: gold.withOpacity(.2), child: Text('${ids[i]}')),
                          const SizedBox(width: 12),
                          Expanded(child: Text('سورة ${quran.getSurahNameArabic(ids[i])}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600))),
                          Text('⭐ ${memOf(ids[i]).split('1').length - 1}/${quran.getVerseCount(ids[i])}', style: const TextStyle(color: gold)),
                        ])))),
        ]));
  }
}

class KidsSurah extends StatefulWidget {
  final int s;
  const KidsSurah(this.s, {super.key});
  @override
  State<KidsSurah> createState() => _KS();
}

class _KS extends State<KidsSurah> {
  final ap = AudioPlayer();
  int v = 1, run = 0, rep = 0;
  bool playing = false;
  int get n => quran.getVerseCount(widget.s);
  int get reps => S.i.n('reps', 3);

  @override
  void dispose() {
    run++;
    ap.dispose();
    super.dispose();
  }

  void toggleMem() {
    final m = memOf(widget.s).split('');
    m[v - 1] = m[v - 1] == '1' ? '0' : '1';
    S.i.p.setString('mem_${widget.s}', m.join());
    if (S.i.b('vib', true)) HapticFeedback.mediumImpact();
    setState(() {});
  }

  Future<void> play() async {
    if (playing) {
      run++;
      await ap.stop();
      setState(() => playing = false);
      return;
    }
    final my = ++run;
    setState(() => playing = true);
    final u = 'https://everyayah.com/data/Husary_128kbps/${widget.s.toString().padLeft(3, '0')}${v.toString().padLeft(3, '0')}.mp3';
    try {
      for (var r = 1; r <= reps && my == run; r++) {
        setState(() => rep = r);
        await ap.play(UrlSource(u));
        await ap.onPlayerComplete.first.timeout(const Duration(minutes: 2));
      }
    } catch (_) {
      if (mounted && my == run) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر تشغيل الصوت، تأكد من الإنترنت')));
    }
    if (mounted && my == run) {
      setState(() {
        playing = false;
        rep = 0;
      });
    }
  }

  void go(int nv) {
    run++;
    ap.stop();
    setState(() {
      v = nv.clamp(1, n);
      playing = false;
      rep = 0;
    });
  }

  @override
  Widget build(BuildContext c) {
    final mem = memOf(widget.s);
    final cnt = mem.split('1').length - 1;
    final isM = mem[v - 1] == '1';
    return pg(
        c,
        'سورة ${quran.getSurahNameArabic(widget.s)}',
        Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: TweenAnimationBuilder<double>(tween: Tween(end: cnt / n), duration: const Duration(milliseconds: 400), builder: (_, x, __) => LinearProgressIndicator(value: x, minHeight: 10, color: gold)))),
          if (cnt == n) const Padding(padding: EdgeInsets.all(6), child: Text('ما شاء الله! حفظت السورة كاملة 🌟', style: TextStyle(color: gold, fontSize: 20, fontWeight: FontWeight.bold))),
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: G(
                      color: isM ? green.withOpacity(.3) : null,
                      child: Center(
                          child: SingleChildScrollView(
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('آية $v من $n', style: const TextStyle(color: gold)),
                        const SizedBox(height: 10),
                        AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            child: Text(quran.getVerse(widget.s, v, verseEndSymbol: true), key: ValueKey(v), textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'QuranFont', fontSize: 36, height: 2.2))),
                        if (rep > 0) Text('التكرار $rep من $reps', style: const TextStyle(color: gold, fontSize: 16)),
                      ])))))),
          Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                IconButton(iconSize: 34, icon: const Icon(Icons.skip_next_rounded), onPressed: v < n ? () => go(v + 1) : null),
                IconButton(iconSize: 64, color: gold, icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded), onPressed: play),
                IconButton(iconSize: 34, icon: const Icon(Icons.skip_previous_rounded), onPressed: v > 1 ? () => go(v - 1) : null),
                IconButton(iconSize: 40, color: gold, icon: Icon(isM ? Icons.star_rounded : Icons.star_border_rounded), onPressed: toggleMem),
                IconButton(iconSize: 30, icon: const Icon(Icons.lightbulb_outline_rounded), tooltip: 'معنى الآية', onPressed: () => showTafsir(c, widget.s, v)),
                TextButton(
                    onPressed: () => setState(() => S.i.set('reps', repOpts[(repOpts.indexOf(reps) + 1) % repOpts.length])),
                    child: Text('×$reps', style: const TextStyle(fontSize: 18))),
              ])),
        ]));
  }
}
