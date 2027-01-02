import 'dart:async';
import 'package:flutter/material.dart' hide Badge;
import '../app.dart';
import '../chance.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'fans.dart' show tell;
import 'series.dart';

/* ---------- the daily quiz ---------- */
class Question {
  final int id;
  final String text, note;
  final List<String> answers;
  final int? pick, right;
  Question(Json j) : id = whole(j['id']), text = str(j['q']), note = str(j['note']), answers = words(j['o']), pick = j['pick'] is num ? whole(j['pick']) : null, right = j['right'] is num ? whole(j['right']) : null;
}

class Quiz {
  final List<Question> list;
  final int points, done, right, run;
  Quiz(Json j) : list = many(j['q'], Question.new), points = whole(j['points']), done = whole(j['done']), right = whole(j['ok']), run = whole(j['run']);
  bool get over => done >= list.length;
}

class Medal {
  final String name, text, key;
  final bool got;
  Medal(Json j) : key = str(j['k']), name = str(j['n']), text = str(j['d']), got = yes(j['got']);
}

class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key});
  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  Quiz? now;
  int busy = 0;
  int turn = 0;

  Future<void> answer(Question q, int pick) async {
    if (busy > 0 || q.pick != null) return;
    setState(() => busy = q.id);
    final (d, no, old) = await app.answer(q.id, pick);
    if (!mounted) return;
    setState(() {
      busy = 0;
      now = d ?? now;
      if (old) { now = null; turn++; } // midnight has passed: load the new ones
    });
    if (no.isNotEmpty) tell(context, no);
    if (d != null && d.over) tell(context, 'That is the quiz of today: ${d.right} of ${d.list.length} right. New questions tomorrow.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PineBar('Daily quiz'),
        body: Load<Quiz>(
          key: ValueKey(turn), get: () async => now = await app.quiz(), goneText: 'The quiz is closed at the moment.',
          show: (c, first, again) {
            final d = now ?? first, p = Pal.of(c);
            return PullList(again: again, id: 'quiz', children: [
              Panel(child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.over ? '${d.right} of ${d.list.length} right today' : d.done > 0 ? '${d.done} of ${d.list.length} answered' : 'Five questions, new ones every day', style: st(17, b: true)),
                  Text(d.run > 1 ? '${d.run} days in a row' : 'A right answer is worth ${d.points} points.', style: st(14.5, c: p.mu)),
                ])),
                const SizedBox(width: 12),
                Text('${d.right * d.points}', style: big(32, c: p.tx)), const SizedBox(width: 5), Text('points', style: st(14, c: p.mu)),
              ])),
              for (final (i, q) in d.list.indexed) Padding(padding: const EdgeInsets.only(top: 12), child: _question(c, d, q, i)),
              if (d.over) ...[const SizedBox(height: 16), Align(alignment: Alignment.centerLeft, child: Pill('Leaderboard', onTap: () => Navigator.pushNamed(c, '/leaders')))],
              const Note('For fun only. No money can be won or lost.'),
            ]);
          },
        ),
      );

  Widget _question(BuildContext c, Quiz d, Question q, int i) {
    final p = Pal.of(c), open = q.pick == null;
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Question ${i + 1} of ${d.list.length}', style: st(14, c: p.mu)), const SizedBox(height: 3),
      Text(q.text, style: st(18, b: true, h: 1.3)), const SizedBox(height: 4),
      for (final (n, t) in q.answers.indexed) Padding(padding: const EdgeInsets.only(top: 9), child: Semantics(button: open, selected: q.pick == n, child: Material(
        color: p.card, clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(width: 2, color: open ? p.line : n == q.right ? const Color(0xFF1E7F63) : n == q.pick ? (p.dark ? p.hot : red) : p.line)),
        child: InkWell(onTap: open && busy == 0 ? () => answer(q, n) : null, child: Container(
          constraints: const BoxConstraints(minHeight: 50), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(children: [
            Expanded(child: Text(t, style: st(16, b: open || n == q.right || n == q.pick, c: open || n == q.right || n == q.pick ? p.tx : p.mu))),
            if (!open && n == q.right) Text('Right', style: st(14, b: true)) else if (!open && n == q.pick) Text('Your answer', style: st(14)),
          ]),
        )),
      ))),
      if (!open) Padding(padding: const EdgeInsets.only(top: 11), child: Semantics(liveRegion: true, child: Text('${q.pick == q.right ? 'Right.' : 'Not this time.'} ${q.note}'.trim(), style: st(15, c: p.mu, h: 1.35)))),
    ]));
  }
}

/// What a fan has earned so far, and what is still to come.
class Medals extends StatelessWidget {
  final List<Medal> l;
  const Medals(this.l, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Panel(child: Column(children: [
      for (final (i, x) in l.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 12), child: Semantics(container: true, label: '${x.name}: ${x.text}. ${x.got ? 'You have it.' : 'Not yet.'}', excludeSemantics: true, child: Row(children: [
        Container(width: 36, height: 36, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: x.got ? gold : null, border: x.got ? null : Border.all(color: p.line, width: 2)), child: Icon(x.got ? Icons.star_rounded : Icons.lock_outline, size: x.got ? 24 : 17, color: x.got ? ink : p.mu)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(x.name, style: st(16, b: true, c: x.got ? p.tx : p.mu)), Text(x.text, style: st(14, c: p.mu))])),
      ]))),
    ]));
  }
}

/// The way in to the quiz from the home screen.
class QuizCard extends StatelessWidget {
  const QuizCard({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: app.config, builder: (context, _) => !app.config.value.quiz ? const SizedBox.shrink() : Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Panel(onTap: () => Navigator.pushNamed(context, '/quiz'), child: Row(children: [
          Container(width: 44, height: 44, alignment: Alignment.center, decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.quiz_outlined, color: ink, size: 25)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Daily quiz', style: st(18, b: true)), Text('Five questions, new ones every day', style: st(14.5, c: Pal.of(context).mu))])),
          Icon(Icons.chevron_right, color: Pal.of(context).mu),
        ])),
      ));
}

/* ---------- two players side by side ---------- */
class Half {
  final int id;
  final String name, team, role, image;
  Half(Json j) : id = whole(j['id']), name = str(j['n']), team = str(j['team']), role = str(j['role']), image = str(j['img']);
  String get sub => [role, team].where((s) => s.isNotEmpty).join(', ');
}

class Duel {
  final Half a, b;
  /// What it is, the left number, the right number, and which one is better: 1, 2 or 0.
  final List<(String, String, String, int)> rows;
  final List<Outing> formA, formB;
  Duel(Json j)
      : a = Half(obj(j['a'])), b = Half(obj(j['b'])), formA = many(j['fa'], Outing.new), formB = many(j['fb'], Outing.new),
        rows = [for (final x in j['rows'] is List ? j['rows'] as List : const []) if (x is List && x.length > 3) (str(x[0]), str(x[1]), str(x[2]), whole(x[3]))];
}

class DuelScreen extends StatelessWidget {
  final int a, b;
  const DuelScreen(this.a, this.b, {super.key});
  @override
  Widget build(BuildContext context) => Load<Duel>(
        get: () => app.duel(a, b), goneText: 'One of these players is not here any more.',
        show: (c, d, again) {
          final p = Pal.of(c);
          Widget head(Half h) => Expanded(child: InkWell(onTap: () => openPlayer(c, h.id), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6), child: Column(children: [
            Container(padding: const EdgeInsets.all(3), decoration: const BoxDecoration(shape: BoxShape.circle, color: gold), child: Face(h.name, h.image, size: 76, onPine: true, round: true)),
            const SizedBox(height: 9), Text(h.name, textAlign: TextAlign.center, style: st(18, b: true, c: Colors.white)), if (h.sub.isNotEmpty) Text(h.sub, textAlign: TextAlign.center, style: st(14, c: mist)),
          ]))));
          Widget num(String t, bool best) => Expanded(child: Center(child: Container(padding: const EdgeInsets.fromLTRB(6, 2, 6, 3), decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 3, color: best ? (p.dark ? gold : red) : Colors.transparent))), child: Text(t, textAlign: TextAlign.center, style: st(18, b: best)))));
          return Scaffold(
            appBar: const PineBar('Two players'),
            body: RefreshIndicator(onRefresh: again, child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(c).bottom), children: [
              Ground(padding: EdgeInsets.fromLTRB(edge(c), 8, edge(c), 18), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [head(d.a), head(d.b)])),
              Padding(padding: EdgeInsets.fromLTRB(edge(c), 14, edge(c), 0), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Panel(padding: EdgeInsets.zero, child: Column(children: [
                  for (final (i, r) in d.rows.indexed) Semantics(container: true, label: '${r.$1}: ${d.a.name} ${r.$2}, ${d.b.name} ${r.$3}', excludeSemantics: true, child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6), decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: p.line))),
                    child: Row(children: [num(r.$2, r.$4 == 1), SizedBox(width: 118, child: Text(r.$1, textAlign: TextAlign.center, style: st(14.5, c: p.mu))), num(r.$3, r.$4 == 2)]),
                  )),
                ])),
                Padding(padding: const EdgeInsets.fromLTRB(4, 9, 4, 0), child: Text('From the matches on CricLoop, not a whole career. The better number is marked.', style: st(14, c: p.mu))),
                for (final (h, l) in [(d.a, d.formA), (d.b, d.formB)]) if (FormBars.fits(l, true) || FormBars.fits(l, false)) ...[
                  Head(h.name),
                  Panel(child: Column(children: [if (FormBars.fits(l, true)) FormPanel('Runs in the last matches', l, true), if (FormBars.fits(l, true) && FormBars.fits(l, false)) const SizedBox(height: 16), if (FormBars.fits(l, false)) FormPanel('Wickets in the last matches', l, false)])),
                ],
                const SizedBox(height: 18),
                Align(alignment: Alignment.centerLeft, child: Pill('Another player', line: true, onTap: () => Navigator.pushReplacementNamed(c, '/compare/${d.a.id}'))),
              ])),
            ])),
          );
        },
      ).framed();
}

/// The second player: first the ones that are close, then whoever is typed.
class RivalScreen extends StatefulWidget {
  final int id;
  const RivalScreen(this.id, {super.key});
  @override
  State<RivalScreen> createState() => _RivalScreenState();
}

class _RivalScreenState extends State<RivalScreen> {
  final box = TextEditingController();
  Timer? wait;
  String q = '';
  @override
  void dispose() {
    wait?.cancel();
    box.dispose();
    super.dispose();
  }

  void typed(String s) {
    wait?.cancel();
    wait = Timer(const Duration(milliseconds: 350), () { if (mounted) setState(() => q = s.trim()); });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PineBar('', child: TextField(
          controller: box, onChanged: typed, textInputAction: TextInputAction.search, cursorColor: gold, style: st(18, c: Colors.white),
          decoration: InputDecoration(hintText: 'Compare with', hintStyle: st(18, c: const Color(0xFF9DB9B1)), border: InputBorder.none),
        )),
        body: Load<(Half, List<Half>)>(
          key: ValueKey(q), get: () => app.rivals(widget.id, q), goneText: 'This player is not here any more.',
          show: (c, d, again) => PullList(again: again, id: 'rivals$q', children: [
            if (d.$2.isEmpty) const Note('Nobody by that name here.') else sheet([
              for (final h in d.$2) Semantics(container: true, button: true, child: InkWell(onTap: () => Navigator.pushReplacementNamed(c, '/compare/${d.$1.id}-${h.id}'), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Row(children: [
                Face(h.name, h.image, size: 42, round: true), const SizedBox(width: 13),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(h.name, style: st(16.5, b: true)), if (h.sub.isNotEmpty) Text(h.sub, style: st(14, c: Pal.of(c).mu))])),
              ])))),
            ]),
          ]),
        ),
      );
}
