part of 'main.dart';

// ================= بيانات الأحاديث =================
Future<Directory> dataDir() async => Directory('${(await getApplicationDocumentsDirectory()).path}/data').create(recursive: true);

Future<List<dynamic>> hadithDb(String name) async {
  try {
    final l = jsonDecode(await rootBundle.loadString('assets/data/hadith_$name.json')) as List<dynamic>;
    if (l.isNotEmpty) return l;
  } catch (_) {}
  try {
    final f = File('${(await dataDir()).path}/hadith_$name.json');
    if (await f.exists()) return jsonDecode(await f.readAsString()) as List<dynamic>;
    final rs = await (await HttpClient().getUrl(Uri.parse('https://raw.githubusercontent.com/fawazahmed0/hadith-api/1/editions/ara-$name.min.json'))).close();
    if (rs.statusCode != 200) return [];
    final body = await rs.transform(utf8.decoder).join();
    final out = <List<dynamic>>[];
    for (final h in (jsonDecode(body) as Map)['hadiths'] as List) {
      final n = h['hadithnumber'];
      final tx = (h['text'] as String).trim();
      if (tx.isNotEmpty) out.add([(n is num && n == n.toInt()) ? n.toInt() : n, tx]);
    }
    if (out.isNotEmpty) await f.writeAsString(jsonEncode(out));
    return out;
  } catch (_) {
    return [];
  }
}

String strip(String s) => s.replaceAll(RegExp('[\u064B-\u065F\u0670\u0640]'), '');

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

const storyRefs = <String, List<(int, int, int)>>{
  'آدم عليه السلام': [(2, 30, 39), (7, 11, 25)],
  'إدريس عليه السلام': [(19, 56, 57)],
  'نوح عليه السلام': [(11, 25, 49), (29, 14, 14), (71, 1, 28)],
  'هود عليه السلام': [(7, 65, 72), (11, 50, 60), (69, 6, 8)],
  'صالح عليه السلام': [(7, 73, 79), (11, 61, 68)],
  'إبراهيم عليه السلام': [(21, 51, 73), (37, 99, 113), (2, 124, 131)],
  'لوط عليه السلام': [(7, 80, 84), (11, 69, 83)],
  'إسماعيل عليه السلام': [(37, 100, 111), (2, 127, 127), (19, 54, 54)],
  'إسحاق ويعقوب عليهما السلام': [(11, 71, 71), (2, 132, 133)],
  'يوسف عليه السلام': [(12, 1, 111)],
  'أيوب عليه السلام': [(21, 83, 84), (38, 41, 44)],
  'شعيب عليه السلام': [(7, 85, 93), (11, 84, 95)],
  'موسى عليه السلام': [(20, 9, 98), (28, 3, 43), (26, 10, 68)],
  'هارون عليه السلام': [(20, 25, 36), (20, 90, 94)],
  'داود عليه السلام': [(38, 17, 26), (34, 10, 11), (2, 251, 251)],
  'سليمان عليه السلام': [(27, 15, 44), (38, 30, 40)],
  'يونس عليه السلام': [(21, 87, 88), (37, 139, 148)],
  'زكريا ويحيى عليهما السلام': [(19, 2, 15), (3, 38, 41)],
  'عيسى عليه السلام': [(3, 45, 59), (19, 16, 36), (5, 110, 118), (61, 6, 6)],
  'محمد ﷺ': [(96, 1, 5), (33, 40, 40), (21, 107, 107)],
};

const podcastId = '1814935686';

const kMuhammadStory = 'https://archive.org/download/prophets_stories_Nabel-ElAwadde/%D9%82%D8%B5%D8%A9%20%D9%85%D8%AD%D9%85%D8%AF%20%D8%B5%D9%84%D9%91%20%D8%A7%D9%84%D9%84%D9%87%20%D8%B9%D9%84%D9%8A%D9%87%20%D9%88%20%D8%B3%D9%84%D9%85.mp3';
const podcastPage = 'https://podcasts.apple.com/qa/podcast/%D9%82%D8%B5%D8%B5-%D8%A7%D9%84%D8%A3%D9%86%D8%A8%D9%8A%D8%A7%D8%A1/id1814935686';

int epNo(Map m) => int.tryParse(RegExp(r'الحلقة\s*\((\d+)\)').firstMatch('${m['d']}')?.group(1) ?? '') ?? 999;

Future<List<Map<String, dynamic>>> loadEpisodes() async {
  final f = File('${(await dataDir()).path}/podcast_$podcastId.json');
  try {
    final rs = await (await HttpClient().getUrl(Uri.parse('https://itunes.apple.com/lookup?id=$podcastId&media=podcast&entity=podcastEpisode&limit=200'))).close();
    if (rs.statusCode == 200) {
      final j = jsonDecode(await rs.transform(utf8.decoder).join()) as Map;
      final out = <Map<String, dynamic>>[];
      for (final r in j['results'] as List) {
        if (r['episodeUrl'] != null) {
          out.add({
            't': '${r['trackName'] ?? ''}',
            'u': '${r['episodeUrl']}',
            's': ((r['trackTimeMillis'] ?? 0) as num) ~/ 1000,
            'd': '${r['description'] ?? r['shortDescription'] ?? ''}',
            'r': '${r['releaseDate'] ?? ''}',
          });
        }
      }
      if (out.isNotEmpty) {
        out.sort((a, b) {
          final x = epNo(a), y = epNo(b);
          return x != y ? x.compareTo(y) : '${a['r']}'.compareTo('${b['r']}');
        });
        await f.writeAsString(jsonEncode(out));
        return out;
      }
    }
  } catch (_) {}
  try {
    if (await f.exists()) return (jsonDecode(await f.readAsString()) as List).cast<Map<String, dynamic>>();
  } catch (_) {}
  return [];
}

String mmss(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

class StoriesPage extends StatefulWidget {
  const StoriesPage({super.key});
  @override
  State<StoriesPage> createState() => _SPG();
}

class _SPG extends State<StoriesPage> {
  int tab = 0, cur = -1;
  final ap = AudioPlayer();
  List<Map<String, dynamic>> eps = [];
  bool loading = true, playing = false;
  Duration pos = Duration.zero, dur = Duration.zero;
  final subs = <StreamSubscription>[];

  @override
  void initState() {
    super.initState();
    load();
    subs.add(ap.onPositionChanged.listen((p) {
      if (mounted) setState(() => pos = p);
    }));
    subs.add(ap.onDurationChanged.listen((d) {
      if (mounted) setState(() => dur = d);
    }));
    subs.add(ap.onPlayerComplete.listen((_) {
      if (!mounted) return;
      if (cur >= 0 && cur < eps.length - 1) {
        playAt(cur + 1);
      } else {
        setState(() => playing = false);
      }
    }));
  }

  @override
  void dispose() {
    for (final s in subs) {
      s.cancel();
    }
    ap.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() => loading = true);
    final l = await loadEpisodes();
    l.removeWhere((e) => e['x'] == 1);
    l.add({
      't': 'قصة محمد ﷺ — الشيخ نبيل العوضي',
      'u': kMuhammadStory,
      's': 0,
      'd': '',
      'r': '',
      'x': 1,
    });
    if (mounted) {
      setState(() {
        eps = l;
        loading = false;
      });
    }
  }

  Future<void> playAt(int i) async {
    setState(() {
      cur = i;
      playing = true;
      pos = Duration.zero;
      dur = Duration.zero;
    });
    try {
      await ap.play(UrlSource((eps[i]['u'] as String).replaceFirst('http://', 'https://')));
    } catch (_) {
      if (mounted) {
        setState(() => playing = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر تشغيل الحلقة، تأكد من الإنترنت')));
      }
    }
  }

  Future<void> toggle() async {
    if (cur < 0) return playAt(0);
    if (playing) {
      await ap.pause();
    } else {
      await ap.resume();
    }
    setState(() => playing = !playing);
  }

  Future<void> seekBy(int s) async {
    final n = pos + Duration(seconds: s);
    await ap.seek(n < Duration.zero ? Duration.zero : n);
  }

  Widget audio(BuildContext c) {
    return Column(children: [
      Expanded(
          child: ListView(padding: const EdgeInsets.all(12), children: [
        Fx(
            0,
            G(
                child: Column(children: [
              const Text('بودكاست «قصص الأنبياء»', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: gold)),
              const SizedBox(height: 6),
              const Text('إعداد وتقديم: د. علي بشير أحمد — Podcast Record\nحكايات الأنبياء كما وردت في القرآن الكريم والسنة النبوية', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.8)),
              const SizedBox(height: 4),
              const Text('المحتوى ملك لأصحابه، والتطبيق يشغّله عبر الخلاصة العامة للبودكاست', textAlign: TextAlign.center, style: TextStyle(fontSize: 11)),
              TextButton.icon(onPressed: () => launchUrl(Uri.parse(podcastPage), mode: LaunchMode.externalApplication), icon: const Icon(Icons.open_in_new, size: 18), label: const Text('فتح في Apple Podcasts')),
            ]))),
        const SizedBox(height: 10),
        if (loading) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: gold))),
        if (!loading && eps.isEmpty)
          G(
              child: Column(children: [
            const Text('تعذّر تحميل الحلقات.\nيلزم إنترنت، ثم تُحفظ القائمة على جهازك.', textAlign: TextAlign.center),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: load, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة')),
          ])),
        for (var i = 0; i < eps.length; i++)
          Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: G(
                  color: i == cur ? green.withOpacity(.35) : null,
                  onTap: () => playAt(i),
                  child: Row(children: [
                    CircleAvatar(backgroundColor: gold.withOpacity(.2), child: Text('${i + 1}')),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${eps[i]['t']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      if ((eps[i]['s'] as int) > 0) Text(mmss(eps[i]['s'] as int), style: const TextStyle(fontSize: 12, color: gold)),
                    ])),
                    Icon(i == cur && playing ? Icons.graphic_eq_rounded : Icons.play_circle_fill_rounded, color: gold, size: 32),
                  ]))),
      ])),
      if (cur >= 0)
        Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: G(
                pad: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${eps[cur]['t']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
                  Slider(
                      value: dur.inSeconds > 0 ? m.min(pos.inSeconds.toDouble(), dur.inSeconds.toDouble()) : 0,
                      max: dur.inSeconds > 0 ? dur.inSeconds.toDouble() : 1,
                      onChanged: (v) => ap.seek(Duration(seconds: v.toInt()))),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text(mmss(pos.inSeconds), style: const TextStyle(fontSize: 12)),
                    Row(children: [
                      IconButton(icon: const Icon(Icons.skip_next_rounded), onPressed: cur > 0 ? () => playAt(cur - 1) : null),
                      IconButton(icon: const Icon(Icons.forward_10_rounded), onPressed: () => seekBy(10)),
                      IconButton(iconSize: 44, color: gold, icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded), onPressed: toggle),
                      IconButton(icon: const Icon(Icons.replay_10_rounded), onPressed: () => seekBy(-10)),
                      IconButton(icon: const Icon(Icons.skip_previous_rounded), onPressed: cur < eps.length - 1 ? () => playAt(cur + 1) : null),
                    ]),
                    Text(mmss(dur.inSeconds), style: const TextStyle(fontSize: 12)),
                  ]),
                ]))),
    ]);
  }

  Widget read(BuildContext c) => ListView(padding: const EdgeInsets.all(12), children: [
        const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('ملخصات من القرآن الكريم مع الآيات، وللتفصيل اقرأ السور المذكورة', textAlign: TextAlign.center, style: TextStyle(fontSize: 13))),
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
      ]);

  @override
  Widget build(BuildContext c) => pg(
      c,
      'قصص الأنبياء',
      Column(children: [
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              ChoiceChip(label: const Text('🎧 استماع'), selected: tab == 0, onSelected: (_) => setState(() => tab = 0)),
              const SizedBox(width: 10),
              ChoiceChip(label: const Text('📖 قراءة مع الآيات'), selected: tab == 1, onSelected: (_) => setState(() => tab = 1)),
            ])),
        Expanded(child: tab == 0 ? audio(c) : read(c)),
      ]));
}

class StoryPage extends StatelessWidget {
  final String name, text;
  const StoryPage(this.name, this.text, {super.key});
  @override
  Widget build(BuildContext c) {
    final refs = storyRefs[name] ?? const <(int, int, int)>[];
    return pg(
        c,
        name,
        ListView(padding: const EdgeInsets.all(14), children: [
          G(child: SelectableText(text, style: TextStyle(fontSize: S.i.f('fs', 22) - 2, height: 2.1))),
          const SizedBox(height: 12),
          const Text('الآيات الكريمة', textAlign: TextAlign.center, style: TextStyle(color: gold)),
          const SizedBox(height: 8),
          for (final r in refs)
            Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: G(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('سورة ${quran.getSurahNameArabic(r.$1)} — الآيات ${r.$2}${r.$3 > r.$2 ? '–${r.$3}' : ''}', style: const TextStyle(color: gold, fontSize: 14, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text.rich(
                      TextSpan(children: [
                        for (var v = r.$2; v <= r.$3; v++) TextSpan(text: '${quran.getVerse(r.$1, v, verseEndSymbol: true)} '),
                      ]),
                      textAlign: TextAlign.justify,
                      style: TextStyle(fontFamily: 'QuranFont', fontSize: 24, height: 2.1, color: dk(c) ? Colors.white : const Color(0xFF1B1B1B))),
                ]))),
        ]));
  }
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
                      ? Center(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                          const Text('تعذّر تحميل الأحاديث.\nيلزم إنترنت لأول مرة فقط ثم تُحفظ على جهازك.', textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          FilledButton.icon(onPressed: load, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة')),
                        ]))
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
                TextButton(
                    onPressed: () => setState(() => S.i.set('reps', repOpts[(repOpts.indexOf(reps) + 1) % repOpts.length])),
                    child: Text('×$reps', style: const TextStyle(fontSize: 18))),
              ])),
        ]));
  }
}

class PrayBanner extends StatefulWidget {
  const PrayBanner({super.key});
  @override
  State<PrayBanner> createState() => _PBS();
}

class _PBS extends State<PrayBanner> {
  Timer? tm;
  int k = -1;

  void calc() {
    final c = Coordinates(S.i.p.getDouble('lat') ?? 30.0444, S.i.p.getDouble('lng') ?? 31.2357);
    final now = DateTime.now();
    final tt = timesFor(c, now);
    final st = [tt.fajr, tt.dhuhr, tt.asr, tt.maghrib, tt.isha].map((e) => e.toLocal()).toList();
    final en = [tt.sunrise.toLocal(), st[2], st[3], st[4], DateTime(now.year, now.month, now.day, 23, 59, 59)];
    k = -1;
    for (var i = 0; i < 5; i++) {
      if (!now.isBefore(st[i]) && now.isBefore(en[i])) k = i;
    }
  }

  @override
  void initState() {
    super.initState();
    calc();
    tm = Timer.periodic(const Duration(seconds: 8), (_) async {
      await S.i.p.reload();
      if (mounted) setState(calc);
    });
  }

  @override
  void dispose() {
    tm?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    if (k < 0) return const SizedBox.shrink();
    final now = DateTime.now();
    final key = 'pray_${dayKey(now)}';
    final mask = S.i.p.getInt(key) ?? 0;
    if (((mask >> k) & 1) == 1) return const SizedBox.shrink();
    return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Fx(
            0,
            G(
                color: Colors.orange.withOpacity(.25),
                child: Row(children: [
                  const Icon(Icons.notifications_active_rounded, color: Colors.orange, size: 30),
                  const SizedBox(width: 10),
                  Expanded(child: Text('حان وقت صلاة ${prayerNames[k]} — لم تؤكد صلاتك بعد', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                  FilledButton(
                      onPressed: () async {
                        await S.i.p.setInt(key, mask | (1 << k));
                        await cancelReminders(now, k);
                        if (S.i.b('vib', true)) HapticFeedback.mediumImpact();
                        if (mounted) setState(() {});
                      },
                      child: const Text('صليت ✅')),
                ]))));
  }
}
