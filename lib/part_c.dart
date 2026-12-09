part of 'main.dart';

// ================= الصلوات الفائتة + إحصائية الشهر =================
const dayNames = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
const monthNames = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

DateTime dOnly(DateTime d) => DateTime(d.year, d.month, d.day);
String monthKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

// بداية التتبع: أول مرة يشتغل فيها الإصدار ده. قبلها منعتبرش حاجة فاتت.
int trackStartMs() {
  final p = S.i.p;
  var v = p.getInt('trackStart');
  if (v == null) {
    v = DateTime.now().millisecondsSinceEpoch;
    p.setInt('trackStart', v);
  }
  return v;
}

int prayMask(DateTime d) => S.i.p.getInt('pray_${dayKey(d)}') ?? 0;
int qadaMask(DateTime d) => S.i.p.getInt('qada_${dayKey(d)}') ?? 0;

final Map<String, List<(DateTime, DateTime)>> _winCache = {};

// بداية ونهاية وقت كل صلاة في اليوم (الفجر حتى الشروق، العشاء حتى فجر اليوم التالي)
List<(DateTime, DateTime)> prayerWindows(DateTime day) {
  final lat = S.i.p.getDouble('lat') ?? 30.0444, lng = S.i.p.getDouble('lng') ?? 31.2357;
  final key = '${dayKey(day)}|$lat|$lng|${S.i.n('method', 0)}';
  final hit = _winCache[key];
  if (hit != null) return hit;
  final c = Coordinates(lat, lng);
  final t = timesFor(c, day);
  final nx = timesFor(c, DateTime(day.year, day.month, day.day + 1));
  final st = [t.fajr, t.dhuhr, t.asr, t.maghrib, t.isha].map((e) => e.toLocal()).toList();
  final en = [t.sunrise.toLocal(), st[2], st[3], st[4], nx.fajr.toLocal()];
  if (_winCache.length > 200) _winCache.clear();
  return _winCache[key] = [for (var i = 0; i < 5; i++) (st[i], en[i])];
}

class Missed {
  final DateTime day;
  final int k;
  final bool done; // اتقضت
  const Missed(this.day, this.k, this.done);
}

// الصلوات اللي وقتها خلص ومتعلّمش عليها، من آخر [days] يوم (الأحدث أولاً)
List<Missed> missedList({int days = 30, bool withDone = false}) {
  final now = DateTime.now(), start = trackStartMs();
  final out = <Missed>[];
  for (var i = 0; i < days; i++) {
    final day = DateTime(now.year, now.month, now.day - i);
    final pm = prayMask(day), qm = qadaMask(day);
    final w = prayerWindows(day);
    for (var k = 4; k >= 0; k--) {
      if (((pm >> k) & 1) == 1) continue;
      if (w[k].$2.isAfter(now)) continue;
      if (w[k].$1.millisecondsSinceEpoch < start) continue;
      final dn = ((qm >> k) & 1) == 1;
      if (dn && !withDone) continue;
      out.add(Missed(day, k, dn));
    }
  }
  return out;
}

String dayLabel(DateTime d) => dayNames[d.weekday - 1];

// "العصر: السبت، الأحد" لكل صلاة
String missedBody(List<Missed> l) {
  final by = <int, List<String>>{};
  for (final x in l) {
    (by[x.k] ??= []).add(dayLabel(x.day));
  }
  final ks = by.keys.toList()..sort();
  return ks.map((k) => '${prayerNames[k]}: ${by[k]!.join('، ')}').join('\n');
}

NotificationDetails missND(String body) => NotificationDetails(
    android: AndroidNotificationDetails('prayer_missed_v1', 'الصلوات الفائتة',
        importance: Importance.high, priority: Priority.high, styleInformation: BigTextStyleInformation(body)),
    iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true));

Future<void> toggleQada(DateTime d, int k) async {
  final key = 'qada_${dayKey(d)}';
  await S.i.p.setInt(key, qadaMask(d) ^ (1 << k));
  if (S.i.b('vib', true)) HapticFeedback.mediumImpact();
  S.i.bump();
  reschedule();
}

class MonthStat {
  int onTime = 0, missed = 0, madeUp = 0;
  int get pending => missed - madeUp;
  int get total => onTime + missed;
}

MonthStat monthStat(int y, int mo) {
  final now = DateTime.now(), start = trackStartMs(), st = MonthStat();
  final n = DateTime(y, mo + 1, 0).day;
  for (var d = 1; d <= n; d++) {
    final day = DateTime(y, mo, d);
    if (day.isAfter(now)) break;
    final pm = prayMask(day), qm = qadaMask(day);
    final w = prayerWindows(day);
    for (var k = 0; k < 5; k++) {
      if (w[k].$1.isAfter(now)) continue;
      if (((pm >> k) & 1) == 1) {
        st.onTime++;
      } else if (!w[k].$2.isAfter(now) && w[k].$1.millisecondsSinceEpoch >= start) {
        st.missed++;
        if (((qm >> k) & 1) == 1) st.madeUp++;
      }
    }
  }
  return st;
}

String monthText(int y, int mo, MonthStat s) =>
    'صلوات كاملة: ${s.onTime}\nصلوات فائتة: ${s.missed}\nتم قضاؤها: ${s.madeUp}\nمتبقية للقضاء: ${s.pending}';

// أول فتح للتطبيق في شهر جديد: اعرض ملخص الشهر اللي فات مرة واحدة
Future<void> monthSummaryPrompt() async {
  final c = navKey.currentContext;
  if (c == null) return;
  final now = DateTime.now();
  final prev = DateTime(now.year, now.month - 1, 1);
  final key = monthKey(prev);
  if (S.i.p.getString('sumShown') == key) return;
  // ما نعرضش لو التتبع بدأ بعد الشهر ده
  if (trackStartMs() >= DateTime(now.year, now.month, 1).millisecondsSinceEpoch) {
    S.i.p.setString('sumShown', key);
    return;
  }
  S.i.p.setString('sumShown', key);
  final s = monthStat(prev.year, prev.month);
  if (s.total == 0) return;
  if (!c.mounted) return;
  showDialog(
      context: c,
      builder: (d) => AlertDialog(
            title: Text('ملخص شهر ${monthNames[prev.month - 1]} ${prev.year}'),
            content: Text(monthText(prev.year, prev.month, s), style: const TextStyle(fontSize: 18, height: 1.8)),
            actions: [
              if (s.pending > 0)
                TextButton(
                    onPressed: () {
                      Navigator.pop(d);
                      navKey.currentState?.push(MaterialPageRoute(builder: (_) => const MissedPage()));
                    },
                    child: const Text('اقضِ الفائت')),
              TextButton(onPressed: () => Navigator.pop(d), child: const Text('إغلاق')),
            ],
          ));
}

// ================= الصفحة =================
class MissedPage extends StatefulWidget {
  const MissedPage({super.key});
  @override
  State<MissedPage> createState() => _MPG();
}

class _MPG extends State<MissedPage> with WidgetsBindingObserver {
  late DateTime mo = DateTime(DateTime.now().year, DateTime.now().month, 1);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    S.i.p.reload().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      S.i.p.reload().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  Widget stat(String t, int v, Color c) => Column(children: [
        Text('$v', style: TextStyle(color: c, fontSize: 26, fontWeight: FontWeight.bold)),
        const SizedBox(height: 2),
        Text(t, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
      ]);

  @override
  Widget build(BuildContext c) {
    final all = missedList(withDone: true);
    final pend = all.where((x) => !x.done).toList();
    final now = DateTime.now();
    final week = pend.where((x) => dOnly(now).difference(x.day).inDays < 7).toList();
    final st = monthStat(mo.year, mo.month);
    final isCur = mo.year == now.year && mo.month == now.month;
    return pg(
        c,
        'الصلوات الفائتة',
        ListView(padding: const EdgeInsets.all(16), children: [
          Fx(
              0,
              G(
                  child: Column(children: [
                Text(pend.isEmpty ? 'ما عليك صلوات فائتة 🤍' : 'عليك ${pend.length} صلاة فائتة',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                if (week.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(missedBody(week), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.6)),
                ],
              ]))),
          const SizedBox(height: 12),
          for (var i = 0; i < all.length; i++)
            Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: G(
                    color: all[i].done ? green.withOpacity(.3) : Colors.orange.withOpacity(.18),
                    onTap: () async {
                      await toggleQada(all[i].day, all[i].k);
                      if (mounted) setState(() {});
                    },
                    child: Row(children: [
                      Expanded(
                          child: Text('${prayerNames[all[i].k]} — ${dayLabel(all[i].day)} ${all[i].day.day}/${all[i].day.month}',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, decoration: all[i].done ? TextDecoration.lineThrough : null))),
                      all[i].done
                          ? const Icon(Icons.check_circle_rounded, color: gold, size: 30)
                          : FilledButton(onPressed: null, child: const Text('صليتها ✅')),
                    ]))),
          if (all.isEmpty)
            const Padding(padding: EdgeInsets.all(8), child: Text('هتظهر هنا أي صلاة يخلص وقتها ومتأكدش منها.', textAlign: TextAlign.center)),
          const SizedBox(height: 8),
          G(
              child: Column(children: [
            Row(children: [
              IconButton(onPressed: () => setState(() => mo = DateTime(mo.year, mo.month - 1, 1)), icon: const Icon(Icons.chevron_right_rounded)),
              Expanded(child: Text('إحصائية ${monthNames[mo.month - 1]} ${mo.year}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
              IconButton(onPressed: isCur ? null : () => setState(() => mo = DateTime(mo.year, mo.month + 1, 1)), icon: const Icon(Icons.chevron_left_rounded)),
            ]),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              stat('كاملة', st.onTime, green),
              stat('فائتة', st.missed, Colors.orange),
              stat('اتقضت', st.madeUp, gold),
              stat('متبقية', st.pending, Colors.redAccent),
            ]),
            if (st.total > 0) ...[
              const SizedBox(height: 12),
              Text('الالتزام: ${(st.onTime * 100 / st.total).round()}%', style: const TextStyle(fontSize: 14)),
            ],
          ])),
        ]));
  }
}

// ================= بانر في الرئيسية =================
class MissedBanner extends StatefulWidget {
  const MissedBanner({super.key});
  @override
  State<MissedBanner> createState() => _MBS();
}

class _MBS extends State<MissedBanner> {
  Timer? tm;
  @override
  void initState() {
    super.initState();
    tm = Timer.periodic(const Duration(seconds: 30), (_) async {
      await S.i.p.reload();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    tm?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final l = missedList();
    if (l.isEmpty) return const SizedBox.shrink();
    return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Fx(
            0,
            G(
                color: Colors.redAccent.withOpacity(.2),
                onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const MissedPage())).then((_) {
                      if (mounted) setState(() {});
                    }),
                child: Row(children: [
                  const Icon(Icons.history_rounded, color: Colors.redAccent, size: 30),
                  const SizedBox(width: 10),
                  Expanded(child: Text('عليك ${l.length} صلاة فائتة — اضغط لقضائها', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                ]))));
  }
}
