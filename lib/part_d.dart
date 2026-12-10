part of 'main.dart';

// ================= أدوات التاريخ =================
int dayIdx(DateTime d) => DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(2024)).inDays;

// (يوم، شهر، سنة) هجري تقريبي (حساب جدولي، قد يختلف يومًا عن رؤية الهلال)
(int, int, int) hijriOf(DateTime n) {
  final jd = DateTime.utc(n.year, n.month, n.day).millisecondsSinceEpoch ~/ 86400000 + 2440588;
  var l = jd - 1948440 + 10632;
  final nn = (l - 1) ~/ 10631;
  l = l - 10631 * nn + 354;
  final j = ((10985 - l) ~/ 5316) * ((50 * l) ~/ 17719) + (l ~/ 5670) * ((43 * l) ~/ 15238);
  l = l - ((30 - j) ~/ 15) * ((17719 * j) ~/ 50) - (j ~/ 16) * ((15238 * j) ~/ 43) + 29;
  final mo = (24 * l) ~/ 709;
  final d = l - (709 * mo) ~/ 24;
  final y = 30 * nn + j - 30;
  return (d, mo, y);
}

String fmtNum(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);

// ================= الصيام =================
class FastType {
  final String id, title, info;
  final bool dflt;
  final bool Function(DateTime d, int hd, int hm) match;
  final String Function(int hd) msg;
  const FastType(this.id, this.title, this.info, this.match, this.msg, {this.dflt = true});
}

// أيام يحرم صيامها: العيدان وأيام التشريق
bool noFast(int hd, int hm) => (hm == 10 && hd == 1) || (hm == 12 && hd >= 10 && hd <= 13);

final fastTypes = <FastType>[
  FastType(
      'ramadan',
      'صيام رمضان (فرض)',
      'صيام شهر رمضان ركن من أركان الإسلام: «من صام رمضان إيمانًا واحتسابًا غُفر له ما تقدّم من ذنبه» (متفق عليه). ويُنوى الصيام من الليل.',
      (d, hd, hm) => hm == 9,
      (hd) => hd == 1 ? 'غدًا أول أيام شهر رمضان المبارك 🌙 نويتَ الصيام؟ وتقبّل الله منا ومنكم' : 'غدًا $hd رمضان — لا تنسَ السحور ونيّة الصيام'),
  FastType(
      'mon_thu',
      'صيام الاثنين والخميس',
      'كان النبي ﷺ يتحرّى صيام الاثنين والخميس، وقال: «تُعرض الأعمال يوم الإثنين والخميس، فأحب أن يُعرض عملي وأنا صائم» (رواه الترمذي).',
      (d, hd, hm) => hm != 9 && (d.weekday == DateTime.monday || d.weekday == DateTime.thursday),
      (hd) => 'غدًا صيام سنّة'),
  FastType(
      'white',
      'الأيام البيض (13 و14 و15 من كل شهر هجري)',
      'أوصى النبي ﷺ بصيام ثلاثة أيام من كل شهر، وهي الأيام البيض 13 و14 و15 (متفق عليه في وصية صيام ثلاثة أيام، وحدّدها حديث الترمذي والنسائي).',
      (d, hd, hm) => hm != 9 && (hd == 13 || hd == 14 || hd == 15),
      (hd) => 'غدًا من الأيام البيض ($hd من الشهر الهجري)'),
  FastType(
      'rajab',
      'شهر رجب (أول يوم فيه)',
      'رجب من الأشهر الحُرم: ذو القعدة وذو الحجة والمحرم ورجب. والصيام فيه مشروع كغيره، ولم يثبت حديث صحيح بتخصيص رجب بفضل صيام معيّن، فصُم فيه ما تيسّر دون اعتقاد فضل خاص.',
      (d, hd, hm) => hm == 7 && hd == 1,
      (hd) => 'غدًا أول شهر رجب، من الأشهر الحُرم — فاغتنم الصيام فيه'),
  FastType(
      'rajab_all',
      'رجب: تذكير كل يوم (اختياري)',
      'لمن أراد الإكثار من الصيام في رجب: تذكير مساء كل يوم من أيامه.',
      (d, hd, hm) => hm == 7 && hd != 1,
      (hd) => 'غدًا $hd رجب — يوم صيام لمن أراد',
      dflt: false),
  FastType(
      'shaban',
      'شهر شعبان (أول يوم فيه)',
      'قالت عائشة رضي الله عنها: «ما رأيت النبي ﷺ استكمل صيام شهر إلا رمضان، وما رأيته في شهر أكثر صيامًا منه في شعبان» (متفق عليه).',
      (d, hd, hm) => hm == 8 && hd == 1,
      (hd) => 'غدًا أول شعبان — كان النبي ﷺ يُكثر الصيام فيه'),
  FastType(
      'dhul',
      'أول ذي الحجة (عشر ذي الحجة)',
      'قال ﷺ: «ما من أيام العمل الصالح فيها أحب إلى الله من هذه الأيام» يعني العشر (رواه البخاري). ويُستحب صيام التسع الأُول خاصة يوم عرفة.',
      (d, hd, hm) => hm == 12 && hd == 1,
      (hd) => 'غدًا أول ذي الحجة — ابدأ صيام العشر'),
  FastType(
      'arafah',
      'يوم عرفة (9 ذي الحجة)',
      'قال ﷺ: «صيام يوم عرفة أحتسب على الله أن يكفّر السنة التي قبله والسنة التي بعده» (رواه مسلم). وهو لغير الحاج.',
      (d, hd, hm) => hm == 12 && hd == 9,
      (hd) => 'غدًا يوم عرفة — صيامه يكفّر سنتين'),
  FastType(
      'ashura',
      'تاسوعاء وعاشوراء (9 و10 محرم)',
      'قال ﷺ: «صيام يوم عاشوراء أحتسب على الله أن يكفّر السنة التي قبله» (رواه مسلم)، وقال: «لئن بقيت إلى قابل لأصومنّ التاسع» (رواه مسلم).',
      (d, hd, hm) => hm == 1 && (hd == 9 || hd == 10),
      (hd) => hd == 9 ? 'غدًا تاسوعاء (9 محرم)' : 'غدًا عاشوراء (10 محرم) — يكفّر سنة ماضية'),
  FastType(
      'shawwal',
      'ست من شوال',
      'قال ﷺ: «من صام رمضان ثم أتبعه ستًّا من شوال كان كصيام الدهر» (رواه مسلم). تُصام متتابعة أو متفرقة بعد العيد.',
      (d, hd, hm) => hm == 10 && hd == 2,
      (hd) => 'غدًا 2 شوال — ابدأ صيام الست من شوال'),
];

// نصوص الصيام لليوم المحدد (بعد تطبيق إعدادات المستخدم)
List<String> fastingOn(DateTime day) {
  final h = hijriOf(day);
  if (noFast(h.$1, h.$2)) return [];
  return [
    for (final t in fastTypes)
      if (S.i.b('fast_${t.id}', t.dflt) && t.match(day, h.$1, h.$2)) t.msg(h.$1)
  ];
}

class FastingPage extends StatelessWidget {
  const FastingPage({super.key});

  String t(int m) => '${(m ~/ 60) % 12 == 0 ? 12 : (m ~/ 60) % 12}:${(m % 60).toString().padLeft(2, '0')} ${m ~/ 60 >= 12 ? 'م' : 'ص'}';

  @override
  Widget build(BuildContext c) => ListenableBuilder(
      listenable: S.i,
      builder: (c, _) {
        final now = DateTime.now();
        final up = <(DateTime, List<String>)>[];
        for (var i = 1; i <= 60 && up.length < 8; i++) {
          final d = DateTime(now.year, now.month, now.day + i);
          final l = fastingOn(d);
          if (l.isNotEmpty) up.add((d, l));
        }
        return pg(
            c,
            'الصيام',
            ListView(padding: const EdgeInsets.all(14), children: [
              G(
                  child: Column(children: [
                const Text('تذكير قبل يوم الصيام بيوم', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: gold)),
                const SizedBox(height: 6),
                const Text('يصلك تنبيه بصوت مساء اليوم السابق للصيام. التاريخ الهجري تقريبي (حساب جدولي)، فتأكد من ثبوت رؤية الهلال خاصة لرمضان والعيدين.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, height: 1.7)),
                ListTile(title: const Text('وقت التذكير'), trailing: Text(t(S.i.n('fTime', 1260))), onTap: () async {
                  final cur = S.i.n('fTime', 1260);
                  final x = await showTimePicker(context: c, initialTime: TimeOfDay(hour: cur ~/ 60, minute: cur % 60));
                  if (x != null) {
                    S.i.set('fTime', x.hour * 60 + x.minute);
                    reschedule();
                  }
                }),
              ])),
              const SizedBox(height: 12),
              const Text('الأيام القادمة', textAlign: TextAlign.center, style: TextStyle(color: gold, fontSize: 16)),
              const SizedBox(height: 8),
              if (up.isEmpty) const Text('لا توجد أيام صيام مفعّلة قريبًا', textAlign: TextAlign.center),
              for (final u in up)
                Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: G(
                        child: Row(children: [
                      Column(children: [
                        Text('${u.$1.day}/${u.$1.month}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: gold)),
                        Text(dayNames[u.$1.weekday - 1], style: const TextStyle(fontSize: 12)),
                      ]),
                      const SizedBox(width: 14),
                      Expanded(child: Text('${u.$2.join('\n')}\n${hijriOf(u.$1).$1} ${hMonths[hijriOf(u.$1).$2 - 1]}', style: const TextStyle(fontSize: 14, height: 1.6))),
                    ]))),
              const SizedBox(height: 8),
              const Text('أنواع الصيام وتفعيل التذكير', textAlign: TextAlign.center, style: TextStyle(color: gold, fontSize: 16)),
              const SizedBox(height: 8),
              for (final f in fastTypes)
                Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: G(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(f.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                          value: S.i.b('fast_${f.id}', f.dflt),
                          onChanged: (v) {
                            S.i.set('fast_${f.id}', v);
                            reschedule();
                          }),
                      Text(f.info, style: const TextStyle(fontSize: 13, height: 1.8)),
                    ]))),
            ]));
      });
}

// ================= الصدقة =================
String? sadaqaMessage(DateTime day) {
  final s = S.i, h = hijriOf(day);
  if (s.b('sadSpecial', true)) {
    if (h.$2 == 9 && (h.$1 == 1 || (h.$1 >= 21 && h.$1.isOdd))) return 'رمضان من أفضل أوقات الصدقة، وكان النبي ﷺ أجود ما يكون في رمضان. تصدّق ولو بالقليل 🤲';
    if (h.$2 == 12 && (h.$1 == 1 || h.$1 == 9)) return 'من أفضل أيام العام: العمل الصالح فيها أحب إلى الله، ومنه الصدقة. تصدّق اليوم 🤲';
  }
  if (day.weekday == DateTime.friday && s.b('sadFri', true)) return 'الجمعة سيد الأيام، فاجعل لك فيها صدقة ولو يسيرة 🤲';
  if (s.b('sadDaily', false)) return 'ابدأ يومك بصدقة، فما من يوم إلا وملك يدعو للمنفق بالخلف ☀️';
  return null;
}

const sadaqaTimes = <(String, String)>[
  ('كل صباح', 'قال ﷺ: «ما من يوم يصبح العباد فيه إلا ملكان ينزلان، فيقول أحدهما: اللهم أعطِ منفقًا خلفًا، ويقول الآخر: اللهم أعطِ ممسكًا تلفًا» (متفق عليه).'),
  ('في رمضان', 'كان النبي ﷺ أجود الناس، وكان أجود ما يكون في رمضان (متفق عليه).'),
  ('عشر ذي الحجة', 'العمل الصالح فيها أحب إلى الله من غيرها (رواه البخاري)، والصدقة من أفضل الأعمال الصالحة.'),
  ('يوم الجمعة', 'قال جمع من أهل العلم باستحباب الإكثار من الصدقة يوم الجمعة لشرف اليوم.'),
  ('وأنت صحيح شحيح', 'سُئل ﷺ: أي الصدقة أعظم أجرًا؟ قال: «أن تصدّق وأنت صحيح شحيح تخشى الفقر وتأمل الغنى» (متفق عليه).'),
  ('في السر', 'من السبعة الذين يظلهم الله في ظله: «رجل تصدّق بصدقة فأخفاها حتى لا تعلم شماله ما تنفق يمينه» (متفق عليه).'),
  ('عند الذنب والكرب', 'قال ﷺ: «والصدقة تطفئ الخطيئة كما يطفئ الماء النار» (رواه الترمذي).'),
  ('مبكرًا قبل الفوات', 'قال تعالى: ﴿وأنفقوا مما رزقناكم من قبل أن يأتي أحدكم الموت﴾ [المنافقون: 10].'),
];

const sadaqaKinds = <String>[
  'تبسّمك في وجه أخيك صدقة',
  'الكلمة الطيبة صدقة',
  'إماطة الأذى عن الطريق صدقة',
  'كل تسبيحة وتحميدة وتكبيرة وتهليلة صدقة',
  'الأمر بالمعروف والنهي عن المنكر صدقة',
  'إعانة الرجل في دابته أو حمل متاعه صدقة',
  'الإنفاق على الأهل صدقة إذا احتسبتها',
  'سقي الماء من أفضل الصدقات',
];

class SadaqaPage extends StatefulWidget {
  const SadaqaPage({super.key});
  @override
  State<SadaqaPage> createState() => _SDS();
}

class _SDS extends State<SadaqaPage> {
  final income = TextEditingController(), daily = TextEditingController(), amount = TextEditingController(), note = TextEditingController();
  double pct = 5;

  @override
  void dispose() {
    income.dispose();
    daily.dispose();
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  double num_(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '.').trim()) ?? 0;

  List<List<String>> get log => (S.i.p.getStringList('sad_log') ?? []).map((e) => e.split('|')).where((p) => p.length >= 2).toList();

  Future<void> add() async {
    final v = num_(amount);
    if (v <= 0) return;
    final l = S.i.p.getStringList('sad_log') ?? [];
    l.add('${DateTime.now().millisecondsSinceEpoch}|$v|${note.text.replaceAll('|', ' ')}');
    await S.i.p.setStringList('sad_log', l);
    amount.clear();
    note.clear();
    if (S.i.b('vib', true)) HapticFeedback.mediumImpact();
    setState(() {});
  }

  Future<void> del(String ms) async {
    final l = S.i.p.getStringList('sad_log') ?? [];
    l.removeWhere((e) => e.startsWith('$ms|'));
    await S.i.p.setStringList('sad_log', l);
    setState(() {});
  }

  String t(int m) => '${(m ~/ 60) % 12 == 0 ? 12 : (m ~/ 60) % 12}:${(m % 60).toString().padLeft(2, '0')} ${m ~/ 60 >= 12 ? 'م' : 'ص'}';

  Widget row(String a, String b) => Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [Expanded(child: Text(a)), Text(b, style: const TextStyle(color: gold, fontWeight: FontWeight.bold))]));

  Widget head(String s) => Padding(padding: const EdgeInsets.fromLTRB(0, 14, 0, 8), child: Text(s, textAlign: TextAlign.center, style: const TextStyle(color: gold, fontSize: 17, fontWeight: FontWeight.bold)));

  @override
  Widget build(BuildContext c) {
    final now = DateTime.now();
    final inc = num_(income), mon = inc * pct / 100, dly = num_(daily);
    final l = log;
    double sum(bool Function(DateTime) f) => l.fold(0.0, (a, p) {
          final d = DateTime.fromMillisecondsSinceEpoch(int.tryParse(p[0]) ?? 0);
          return f(d) ? a + (double.tryParse(p[1]) ?? 0) : a;
        });
    final thisMonth = sum((d) => d.year == now.year && d.month == now.month), thisYear = sum((d) => d.year == now.year), all = sum((d) => true);
    return ListenableBuilder(
        listenable: S.i,
        builder: (c, _) => pg(
            c,
            'الصدقة',
            ListView(padding: const EdgeInsets.all(14), children: [
              G(
                  child: const Column(children: [
                Text('﴿مَّثَلُ الَّذِينَ يُنفِقُونَ أَمْوَالَهُمْ فِي سَبِيلِ اللَّهِ كَمَثَلِ حَبَّةٍ أَنبَتَتْ سَبْعَ سَنَابِلَ فِي كُلِّ سُنبُلَةٍ مِّائَةُ حَبَّةٍ﴾', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'QuranFont', fontSize: 20, height: 2, color: gold)),
                Text('البقرة: 261', style: TextStyle(fontSize: 12)),
              ])),
              head('حاسبة الصدقة'),
              G(
                  child: Column(children: [
                TextField(controller: income, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'دخلك الشهري')),
                Row(children: [
                  Text('النسبة: ${pct.round()}%'),
                  Expanded(child: Slider(min: 1, max: 30, divisions: 29, value: pct, onChanged: (v) => setState(() => pct = v))),
                ]),
                row('صدقة الشهر', fmtNum(mon)),
                row('صدقة الأسبوع', fmtNum(mon * 12 / 52)),
                row('صدقة اليوم', fmtNum(mon * 12 / 365)),
                row('صدقة السنة', fmtNum(mon * 12)),
                const Divider(),
                TextField(controller: daily, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'أو: مبلغ ثابت تتصدّق به كل يوم')),
                const SizedBox(height: 6),
                row('في الشهر (30 يومًا)', fmtNum(dly * 30)),
                row('في السنة (365 يومًا)', fmtNum(dly * 365)),
                const SizedBox(height: 6),
                const Text('الصدقة تطوّع تختلف عن الزكاة الواجبة (2.5% عند بلوغ النصاب وحولان الحول).', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
                TextButton.icon(onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const ZakatPage())), icon: const Icon(Icons.calculate_rounded), label: const Text('حاسبة الزكاة')),
              ])),
              head('سجل صدقاتي'),
              G(
                  child: Column(children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  Column(children: [Text(fmtNum(thisMonth), style: const TextStyle(color: gold, fontSize: 20, fontWeight: FontWeight.bold)), const Text('هذا الشهر', style: TextStyle(fontSize: 12))]),
                  Column(children: [Text(fmtNum(thisYear), style: const TextStyle(color: gold, fontSize: 20, fontWeight: FontWeight.bold)), const Text('هذه السنة', style: TextStyle(fontSize: 12))]),
                  Column(children: [Text(fmtNum(all), style: const TextStyle(color: gold, fontSize: 20, fontWeight: FontWeight.bold)), const Text('الإجمالي', style: TextStyle(fontSize: 12))]),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(flex: 2, child: TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المبلغ'))),
                  const SizedBox(width: 8),
                  Expanded(flex: 3, child: TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'))),
                ]),
                const SizedBox(height: 8),
                FilledButton.icon(onPressed: add, icon: const Icon(Icons.add), label: const Text('تسجيل صدقة')),
                for (final p in l.reversed.take(10))
                  ListTile(
                      dense: true,
                      title: Text('${fmtNum(double.tryParse(p[1]) ?? 0)}${p.length > 2 && p[2].isNotEmpty ? ' — ${p[2]}' : ''}'),
                      subtitle: Text(() {
                        final d = DateTime.fromMillisecondsSinceEpoch(int.tryParse(p[0]) ?? 0);
                        return '${d.day}/${d.month}/${d.year}';
                      }()),
                      trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => del(p[0]))),
              ])),
              head('أفضل أوقات الصدقة'),
              for (final e in sadaqaTimes)
                Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: G(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.$1, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: gold)),
                      const SizedBox(height: 4),
                      Text(e.$2, style: const TextStyle(fontSize: 13, height: 1.8)),
                    ]))),
              head('تذكيرات الصدقة (بصوت)'),
              G(
                  child: Column(children: [
                SwitchListTile(title: const Text('تذكير كل جمعة'), value: S.i.b('sadFri', true), onChanged: (v) {
                  S.i.set('sadFri', v);
                  reschedule();
                }),
                SwitchListTile(title: const Text('رمضان وعشر ذي الحجة'), value: S.i.b('sadSpecial', true), onChanged: (v) {
                  S.i.set('sadSpecial', v);
                  reschedule();
                }),
                SwitchListTile(title: const Text('تذكير يومي في الصباح'), value: S.i.b('sadDaily', false), onChanged: (v) {
                  S.i.set('sadDaily', v);
                  reschedule();
                }),
                ListTile(title: const Text('وقت التذكير'), trailing: Text(t(S.i.n('sTime', 540))), onTap: () async {
                  final cur = S.i.n('sTime', 540);
                  final x = await showTimePicker(context: c, initialTime: TimeOfDay(hour: cur ~/ 60, minute: cur % 60));
                  if (x != null) {
                    S.i.set('sTime', x.hour * 60 + x.minute);
                    reschedule();
                  }
                }),
              ])),
              head('الصدقة ليست بالمال فقط'),
              G(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final k in sadaqaKinds) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text('• $k', style: const TextStyle(fontSize: 14, height: 1.7))),
              ])),
              const SizedBox(height: 20),
            ])));
  }
}
