part of 'main.dart';

// ================= التسميع: مطابقة الكلام بالنص =================
final _tsMarks = RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]');

String tsNorm(String w) {
  var s = w.replaceAll(_tsMarks, '');
  s = s
      .replaceAll('\u0671', '\u0627')
      .replaceAll('\u0622', '\u0627')
      .replaceAll('\u0623', '\u0627')
      .replaceAll('\u0625', '\u0627')
      .replaceAll('\u0649', '\u064A')
      .replaceAll('\u0629', '\u0647')
      .replaceAll('\u0624', '\u0648')
      .replaceAll('\u0626', '\u064A')
      .replaceAll('\u0621', '');
  return s.trim();
}

// هيكل الكلمة: بدون حروف المد، عشان اختلاف الإملاء العثماني عن الإملاء العادي ما يضرش
String tsSkel(String w) {
  final n = tsNorm(w);
  final k = n.replaceAll(RegExp('[\u0627\u0648\u064A]'), '');
  return k.isEmpty ? n : k;
}

int tsLev(String a, String b) {
  if (a == b) return 0;
  final la = a.length, lb = b.length;
  if (la == 0) return lb;
  if (lb == 0) return la;
  var prev = List<int>.generate(lb + 1, (j) => j);
  for (var i = 1; i <= la; i++) {
    final cur = List<int>.filled(lb + 1, 0);
    cur[0] = i;
    for (var j = 1; j <= lb; j++) {
      final c = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      cur[j] = m.min(m.min(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + c);
    }
    prev = cur;
  }
  return prev[lb];
}

bool tsMatch(String heard, String exp, bool lenient) {
  final h = tsNorm(heard), e = tsNorm(exp);
  if (h == e) return true;
  final hs = tsSkel(heard), es = tsSkel(exp);
  if (hs == es) return true;
  final len = m.max(hs.length, es.length);
  final tol = !lenient ? 0 : (len >= 7 ? 2 : (len >= 4 ? 1 : 0));
  return tsLev(hs, es) <= tol;
}

class TsTok {
  final String t;
  final bool score;
  int st = 0; // 0 لم يُسمَع، 1 صحيح، 2 خطأ، 3 متروك
  String heard = '';
  TsTok(this.t, this.score);
}

// يوزّع الكلمات المسموعة على كلمات النص بالترتيب. يرجّع موضع المؤشر الجديد.
int tsAlign(List<TsTok> toks, List<int> sc, int base, List<String> heard, bool fin, bool lenient) {
  for (var i = base; i < sc.length; i++) {
    toks[sc[i]].st = 0;
    toks[sc[i]].heard = '';
  }
  var p = base;
  final n = fin ? heard.length : heard.length - 1; // آخر كلمة في النتيجة المؤقتة قد تكون ناقصة
  for (var k = 0; k < n && p < sc.length; k++) {
    final w = heard[k];
    bool mt(int o) => p + o < sc.length && tsMatch(w, toks[sc[p + o]].t, lenient);
    if (mt(0)) {
      toks[sc[p]].st = 1;
      p++;
    } else if (tsNorm(w).length < 2) {
      continue;
    } else if (mt(1)) {
      toks[sc[p]].st = 3;
      toks[sc[p + 1]].st = 1;
      p += 2;
    } else if (mt(2)) {
      toks[sc[p]].st = 3;
      toks[sc[p + 1]].st = 3;
      toks[sc[p + 2]].st = 1;
      p += 3;
    } else {
      toks[sc[p]].st = 2;
      toks[sc[p]].heard = w;
      p++;
    }
  }
  return p;
}

List<String> tsStripBasmala(List<String> h) {
  const b = ['بسم', 'الله', 'الرحمن', 'الرحيم'];
  var i = 0;
  while (i < h.length && i < 4 && tsMatch(h[i], b[i], true)) {
    i++;
  }
  return i >= 3 ? h.sublist(i) : h;
}

// ================= صفحة التسميع =================
class TasmeePage extends StatefulWidget {
  const TasmeePage({super.key});
  @override
  State<TasmeePage> createState() => _TSP();
}

class _TSP extends State<TasmeePage> {
  final sp = stt.SpeechToText();
  int sur = 1, from = 1, to = 7;
  bool hide = false, lenient = true, active = false, ready = false, done = false;
  List<TsTok> toks = [];
  List<int> sc = [];
  int pos = 0, baseIdx = 0;
  String transcript = '', msg = '';
  List<String> lastHeard = [];
  String? locale;

  @override
  void initState() {
    super.initState();
    to = m.min(7, quran.getVerseCount(sur));
    build_();
  }

  @override
  void dispose() {
    active = false;
    try {
      sp.cancel();
    } catch (_) {}
    super.dispose();
  }

  void build_() {
    toks = [];
    for (var v = from; v <= to; v++) {
      final plain = quran.getVerse(sur, v), full = quran.getVerse(sur, v, verseEndSymbol: true);
      for (final w in plain.trim().split(RegExp(r'\s+'))) {
        if (w.isEmpty) continue;
        toks.add(TsTok(w, tsNorm(w).isNotEmpty));
      }
      toks.add(TsTok(full.startsWith(plain) ? full.substring(plain.length).trim() : '', false));
    }
    sc = [
      for (var i = 0; i < toks.length; i++)
        if (toks[i].score) i
    ];
    pos = 0;
    baseIdx = 0;
    transcript = '';
    lastHeard = [];
    done = false;
  }

  Future<void> reset() async {
    active = false;
    try {
      await sp.cancel();
    } catch (_) {}
    setState(() {
      msg = '';
      build_();
    });
  }

  void apply(List<String> hw, bool fin) {
    var h = hw;
    if (baseIdx == 0 && from == 1 && sur != 1) h = tsStripBasmala(h);
    pos = tsAlign(toks, sc, baseIdx, h, fin, lenient);
  }

  Future<void> toggle() async {
    if (active) {
      await stop();
      return;
    }
    if (done) {
      setState(build_);
    }
    if (!ready) {
      try {
        ready = await sp.initialize(onStatus: onStatus, onError: onError);
      } catch (e) {
        ready = false;
      }
      if (!ready) {
        setState(() => msg = 'التعرف على الكلام غير متاح. تأكد من السماح بالميكروفون ومن وجود تطبيق Google وحزمة اللغة العربية.');
        return;
      }
      try {
        final ls = await sp.locales();
        final ar = ls.where((l) => l.localeId.toLowerCase().startsWith('ar')).toList();
        if (ar.isEmpty) {
          setState(() => msg = 'لم أجد لغة عربية في خدمة التعرف على الكلام. نزّلها من إعدادات جوجل (الإدخال الصوتي).');
        } else {
          locale = ar.firstWhere((l) => l.localeId.toLowerCase().replaceAll('-', '_') == 'ar_sa', orElse: () => ar.first).localeId;
        }
      } catch (_) {}
    }
    setState(() {
      active = true;
      msg = '';
    });
    listen();
  }

  void listen() {
    if (!active || !mounted) return;
    if (lastHeard.isNotEmpty) {
      apply(lastHeard, true);
      lastHeard = [];
    }
    baseIdx = pos;
    if (pos >= sc.length) {
      finish();
      return;
    }
    sp.listen(
      onResult: onResult,
      localeId: locale,
      listenFor: const Duration(minutes: 3),
      pauseFor: const Duration(seconds: 6),
      listenOptions: stt.SpeechListenOptions(partialResults: true, cancelOnError: false, listenMode: stt.ListenMode.dictation),
    );
  }

  void onResult(stt.SpeechRecognitionResult r) {
    if (!mounted) return;
    final hw = r.recognizedWords.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    setState(() {
      transcript = r.recognizedWords;
      if (r.finalResult) {
        apply(hw, true);
        lastHeard = [];
        baseIdx = pos;
      } else {
        apply(hw, false);
        lastHeard = hw;
      }
    });
    if (pos >= sc.length) finish();
  }

  void restartSoon() {
    Future.delayed(const Duration(milliseconds: 500), () {
      if (active && mounted && !sp.isListening) listen();
    });
  }

  void onStatus(String s) {
    if (active && (s == 'done' || s == 'notListening')) restartSoon();
  }

  void onError(SpeechRecognitionError e) {
    if (!mounted) return;
    if (e.permanent) {
      setState(() {
        active = false;
        msg = 'تعذّر التعرف على الكلام (${e.errorMsg}).';
      });
    } else if (active) {
      restartSoon();
    }
  }

  Future<void> stop() async {
    active = false;
    try {
      await sp.stop();
    } catch (_) {}
    if (lastHeard.isNotEmpty) {
      apply(lastHeard, true);
      lastHeard = [];
      baseIdx = pos;
    }
    if (mounted) setState(() => done = true);
  }

  void finish() {
    active = false;
    try {
      sp.stop();
    } catch (_) {}
    if (mounted) setState(() => done = true);
  }

  Future<void> pickSurah() async {
    final c = context;
    final x = await showModalBottomSheet<int>(
        context: c,
        builder: (ctx) => ListView.builder(
            itemCount: 114,
            itemBuilder: (_, i) => ListTile(title: Text('${i + 1}. ${quran.getSurahNameArabic(i + 1)}'), onTap: () => Navigator.pop(ctx, i + 1))));
    if (x == null) return;
    await reset();
    setState(() {
      sur = x;
      from = 1;
      to = m.min(7, quran.getVerseCount(x));
      build_();
    });
  }

  Widget stepper(String label, int v, int lo, int hi, void Function(int) set) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text(label),
        IconButton(visualDensity: VisualDensity.compact, onPressed: v > lo ? () => set(v - 1) : null, icon: const Icon(Icons.remove_circle_outline)),
        Text('$v', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        IconButton(visualDensity: VisualDensity.compact, onPressed: v < hi ? () => set(v + 1) : null, icon: const Icon(Icons.add_circle_outline)),
      ]);

  Widget stat(String t, int v, Color c) => Column(children: [
        Text('$v', style: TextStyle(color: c, fontSize: 24, fontWeight: FontWeight.bold)),
        Text(t, style: const TextStyle(fontSize: 12)),
      ]);

  @override
  Widget build(BuildContext c) {
    final cnt = quran.getVerseCount(sur);
    final dark = dk(c);
    final okC = dark ? const Color(0xFF81C784) : const Color(0xFF2E7D32);
    const red = Color(0xFFE53935);
    final cur = pos < sc.length ? sc[pos] : -1;
    final spans = <InlineSpan>[];
    for (var i = 0; i < toks.length; i++) {
      final t = toks[i];
      TextStyle? s;
      if (!t.score) {
        s = const TextStyle(color: gold);
      } else if (t.st == 1) {
        s = TextStyle(color: okC);
      } else if (t.st == 2) {
        s = const TextStyle(color: red, fontWeight: FontWeight.bold, decoration: TextDecoration.underline, decorationStyle: TextDecorationStyle.wavy, decorationColor: red);
      } else if (t.st == 3) {
        s = TextStyle(color: red, backgroundColor: red.withOpacity(.15));
      } else if (hide) {
        s = TextStyle(color: Colors.transparent, decoration: TextDecoration.underline, decorationColor: Colors.grey.withOpacity(.6));
      } else if (i == cur && active) {
        s = TextStyle(backgroundColor: gold.withOpacity(.45));
      }
      spans.add(TextSpan(text: t.t, style: s));
      spans.add(const TextSpan(text: ' '));
    }
    final ok = sc.where((i) => toks[i].st == 1).length, bad = sc.where((i) => toks[i].st == 2).length, skip = sc.where((i) => toks[i].st == 3).length;
    final left = sc.length - pos;
    final judged = ok + bad + skip;
    final wrongList = [for (final i in sc) if (toks[i].st == 2 || toks[i].st == 3) toks[i]];
    return pg(
        c,
        'التسميع',
        ListView(padding: const EdgeInsets.all(14), children: [
          G(
              child: Column(children: [
            ListTile(contentPadding: EdgeInsets.zero, title: Text('سورة ${quran.getSurahNameArabic(sur)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)), trailing: const Icon(Icons.expand_more), onTap: active ? null : pickSurah),
            Wrap(alignment: WrapAlignment.center, children: [
              stepper('من آية ', from, 1, cnt, (v) => setState(() {
                    from = v;
                    if (to < from) to = from;
                    if (to > from + 39) to = from + 39;
                    build_();
                  })),
              stepper('إلى ', to, from, m.min(cnt, from + 39), (v) => setState(() {
                    to = v;
                    build_();
                  })),
            ]),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('إخفاء الآيات (تسميع من الحفظ)'), value: hide, onChanged: (v) => setState(() => hide = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('تساهل في مطابقة الكلمات'), subtitle: const Text('يقلل الأخطاء الكاذبة الناتجة عن اختلاف الإملاء'), value: lenient, onChanged: active ? null : (v) => setState(() => lenient = v)),
          ])),
          const SizedBox(height: 12),
          G(child: Text.rich(TextSpan(style: TextStyle(fontFamily: 'QuranFont', fontSize: S.i.f('fs', 22) + 4, height: 2.3), children: spans), textAlign: TextAlign.justify, textDirection: TextDirection.rtl)),
          if (transcript.isNotEmpty && active)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text('سمعتُ: $transcript', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Colors.grey))),
          if (msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(msg, textAlign: TextAlign.center, style: const TextStyle(color: red))),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                child: FilledButton.icon(
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), backgroundColor: active ? red : null),
                    onPressed: toggle,
                    icon: Icon(active ? Icons.stop_rounded : Icons.mic_rounded),
                    label: Text(active ? 'إيقاف' : (pos > 0 && !done ? 'تابع التسميع' : 'ابدأ التسميع'), style: const TextStyle(fontSize: 18)))),
            const SizedBox(width: 10),
            OutlinedButton.icon(onPressed: reset, icon: const Icon(Icons.refresh_rounded), label: const Text('إعادة')),
          ]),
          if (judged > 0) ...[
            const SizedBox(height: 14),
            G(
                child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                stat('صحيحة', ok, okC),
                stat('خطأ', bad, red),
                stat('متروكة', skip, Colors.orange),
                stat('متبقية', left, Colors.grey),
              ]),
              if (judged > 0) Padding(padding: const EdgeInsets.only(top: 8), child: Text('الدقة: ${(ok * 100 / judged).round()}%', style: const TextStyle(fontSize: 15))),
              for (final t in wrongList)
                ListTile(
                    dense: true,
                    leading: Icon(t.st == 2 ? Icons.close_rounded : Icons.remove_circle_outline, color: red),
                    title: Text(t.t, style: const TextStyle(fontFamily: 'QuranFont', fontSize: 22)),
                    subtitle: Text(t.st == 2 ? 'قلتَ: ${t.heard}' : 'لم تُقرأ')),
            ])),
          ],
          const SizedBox(height: 12),
          const Text(
              'ملاحظة: التعرف على الكلام يميّز الكلمات لا الحركات، فلا يكشف خطأ التشكيل (الفتح والضم والكسر) إذا بقيت الكلمة نفسها. وقد يخطئ أحيانًا في سماع كلمة صحيحة، فاعتبره مساعدًا وليس بديلًا عن المعلّم.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, height: 1.7, color: Colors.grey)),
          const SizedBox(height: 20),
        ]));
  }
}
