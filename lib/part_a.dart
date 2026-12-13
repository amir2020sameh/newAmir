part of 'main.dart';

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
      ('صلواتي', Icons.check_circle_outline_rounded, const Color(0xFF43A047), const PrayersPage()),
      ('الصلوات الفائتة', Icons.history_rounded, const Color(0xFFE53935), const MissedPage()),
      ('الصيام', Icons.no_food_rounded, const Color(0xFF7E57C2), const FastingPage()),
      ('الصدقة', Icons.volunteer_activism_rounded, const Color(0xFFEC407A), const SadaqaPage()),
      ('التسميع', Icons.mic_rounded, const Color(0xFF26A69A), const TasmeePage()),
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
        const PrayBanner(),
        const MissedBanner(),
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

final _mqDia = RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED]');

// كلمات الآية (من غير رمز نهاية الآية)
List<String> mqWords(int s, int v) => quran.getVerse(s, v).trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();

// نهاية كل كلمة كنسبة من زمن الآية (حسب عدد الحروف، والكلمة الأخيرة تُمدّ غالبًا)
List<double> mqEnds(List<String> w) {
  if (w.isEmpty) return const [];
  final ws = <double>[
    for (var i = 0; i < w.length; i++) (w[i].replaceAll(_mqDia, '').length + 1.0) + (i == w.length - 1 ? 1.5 : 0),
  ];
  final total = ws.fold(0.0, (a, b) => a + b);
  var acc = 0.0;
  return [
    for (final x in ws) acc += x / total,
  ];
}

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
  // الآية والكلمة اللي بتتقرأ دلوقتي: (سورة، آية، رقم الكلمة)
  final hl = ValueNotifier<(int, int, int)>((0, 0, -1));
  Duration adur = Duration.zero;
  List<double> cum = const [];
  final subs = <StreamSubscription>[];
  final fit = <String, double>{};

  @override
  void initState() {
    super.initState();
    S.i.p.setInt('lastPage', cur);
    subs.add(ap.onDurationChanged.listen((d) => adur = d));
    subs.add(ap.onPositionChanged.listen(onPos));
  }

  void startVerse(int s, int v) {
    cum = mqEnds(mqWords(s, v));
    adur = Duration.zero;
    hl.value = (s, v, 0);
  }

  void clearHl() {
    cum = const [];
    hl.value = (0, 0, -1);
  }

  // تقدير الكلمة الحالية من موضع الصوت ومدة الآية، موزّعة بحسب عدد حروف كل كلمة
  void onPos(Duration p) {
    if (cum.isEmpty || adur.inMilliseconds <= 0) return;
    final d = adur.inMilliseconds;
    final lead = d > 2500 ? 150 : 40, tail = d > 2500 ? 300 : 80;
    final f = ((p.inMilliseconds - lead) / (d - lead - tail)).clamp(0.0, 0.9999);
    var i = cum.indexWhere((e) => f < e);
    if (i < 0) i = cum.length - 1;
    final h = hl.value;
    if (h.$3 != i && h.$1 != 0) hl.value = (h.$1, h.$2, i);
  }

  @override
  void dispose() {
    run++;
    for (final x in subs) {
      x.cancel();
    }
    hl.dispose();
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
      clearHl();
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
            startVerse(s, v);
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
    if (mounted && my == run) {
      clearHl();
      setState(() => playing = false);
    }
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

  Widget one(int pg) => ValueListenableBuilder<(int, int, int)>(valueListenable: hl, builder: (_, h, __) => page(pg, h));

  Widget page(int pg, (int, int, int) h) {
    final spans = <InlineSpan>[];
    final dark = dk(context);
    final verseBg = gold.withOpacity(.10), wordBg = gold.withOpacity(.55);
    for (final d in quran.getPageData(pg)) {
      final s = d['surah'] as int, a = d['start'] as int, b = d['end'] as int;
      if (a == 1) {
        spans.add(TextSpan(text: 'سُورَةُ ${quran.getSurahNameArabic(s)}\n', style: const TextStyle(color: gold, fontWeight: FontWeight.bold)));
        if (s != 1 && s != 9) spans.add(const TextSpan(text: 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ\n'));
      }
      for (var v = a; v <= b; v++) {
        final plain = quran.getVerse(s, v), full = quran.getVerse(s, v, verseEndSymbol: true);
        final tail = full.startsWith(plain) ? full.substring(plain.length) : ' ';
        final act = h.$1 == s && h.$2 == v;
        final ws = mqWords(s, v);
        for (var i = 0; i < ws.length; i++) {
          final on = act && h.$3 == i;
          spans.add(TextSpan(text: ws[i], style: on ? TextStyle(backgroundColor: wordBg, color: dark ? Colors.white : Colors.black) : (act ? TextStyle(backgroundColor: verseBg) : null)));
          if (i < ws.length - 1) spans.add(TextSpan(text: ' ', style: act ? TextStyle(backgroundColor: verseBg) : null));
        }
        spans.add(TextSpan(text: '$tail '));
      }
    }
    return LayoutBuilder(builder: (c, bc) {
      final w = bc.maxWidth - 52, hh = bc.maxHeight - 76;
      final key = '$pg|${w.round()}|${hh.round()}';
      var lo = fit[key] ?? 0;
      if (lo == 0) {
        lo = 12.0;
        var hi = 42.0;
        for (var i = 0; i < 9; i++) {
          final mid = (lo + hi) / 2;
          final tp = TextPainter(text: TextSpan(style: st(mid), children: spans), textDirection: TextDirection.rtl, textAlign: TextAlign.justify)..layout(maxWidth: w);
          if (tp.height <= hh) {
            lo = mid;
          } else {
            hi = mid;
          }
        }
        fit[key] = lo;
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
              SwitchListTile(title: const Text('تنبيه قبل الصلاة بـ 15 دقيقة'), value: s.b('soon', true), onChanged: (v) { s.set('soon', v); reschedule(); }),
              SwitchListTile(title: const Text('أذان الفجر الخاص (الصلاة خير من النوم)'), value: s.b('fajrSpecial', true), onChanged: (v) { s.set('fajrSpecial', v); reschedule(); }),
              SwitchListTile(title: const Text('تذكير تأكيد الصلاة (زر "صليت")'), value: s.b('remind', true), onChanged: (v) { s.set('remind', v); reschedule(); }),
              SwitchListTile(title: const Text('تنبيه عند فوات الصلاة'), value: s.b('missedNotif', true), onChanged: (v) { s.set('missedNotif', v); reschedule(); }),
              SwitchListTile(title: const Text('ملخص يومي بالصلوات الفائتة'), value: s.b('qNotif', true), onChanged: (v) { s.set('qNotif', v); reschedule(); }),
              ListTile(title: const Text('وقت الملخص اليومي'), trailing: Text(t(s.n('qTime', 1200))), onTap: () => pick(c, 'qTime', 1200)),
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
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: () async {
                await testAlert();
                if (c.mounted) {
                  showDialog(context: c, builder: (_) => const AlertDialog(title: Text('تجربة التنبيه'), content: Text('بعد 10 ثوانٍ سيصلك تنبيه بصوت (نغمة قصيرة) مثل تنبيه قبل الصلاة. اقفل الشاشة أو اترك التطبيق وانتظر.')));
                }
              },
              icon: const Icon(Icons.volume_up_rounded),
              label: const Text('تجربة تنبيه الصلاة بصوت (بعد 10 ثوانٍ)'),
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
  final h = hijriOf(DateTime.now());
  return '${h.$1} ${hMonths[h.$2 - 1]} ${h.$3} هـ (تقريبي)';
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
  final x = nidOf(d, k) - 100000;
  final ids = [3000000 + x, for (var r = 0; r < 12; r++) 7000000 + x * 12 + r];
  try {
    await np.cancel(nidOf(d, k));
    for (final i in ids) {
      await np.cancel(i);
    }
  } catch (_) {}
  if (Platform.isAndroid) {
    for (final i in ids) {
      try {
        await adhanCh.invokeMethod('cancel', {'id': i});
      } catch (_) {}
    }
  }
}

@pragma('vm:entry-point')
Future<void> notifTap(NotificationResponse r) async {
  if (r.actionId == null || r.actionId!.isEmpty) {
    final pl = r.payload ?? '';
    navKey.currentState?.push(MaterialPageRoute(
        builder: (_) => pl == 'missed' || pl == 'month'
            ? const MissedPage()
            : pl == 'fast'
                ? const FastingPage()
                : pl == 'sadaqa'
                    ? const SadaqaPage()
                    : const PrayersPage()));
    return;
  }
  if (r.actionId != 'prayed') return;
  final p = (r.payload ?? '').split('|');
  if (p.length < 3) return;
  final sp = await SharedPreferences.getInstance();
  await sp.reload();
  final key = 'pray_${p[0]}';
  await sp.setInt(key, (sp.getInt(key) ?? 0) | (1 << (int.tryParse(p[1]) ?? 0)));
  final x = (int.tryParse(p[2]) ?? 100000) - 100000;
  final n = FlutterLocalNotificationsPlugin();
  await n.cancel(3000000 + x);
  for (var i = 0; i < 12; i++) {
    await n.cancel(7000000 + x * 12 + i);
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
    if (((mask(d) >> k) & 1) == 0 && !prayerWindows(d)[k].$2.isAfter(d)) {
      await toggleQada(d, k);
      if (mounted) setState(() {});
      return;
    }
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
    final m = mask(now) | qadaMask(now), n = count(m);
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
              onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const MissedPage())),
              child: Row(children: const [
                Icon(Icons.history_rounded, color: Colors.redAccent),
                SizedBox(width: 10),
                Expanded(child: Text('الصلوات الفائتة وإحصائية الشهر', style: TextStyle(fontSize: 17))),
                Icon(Icons.chevron_left_rounded),
              ])),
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
