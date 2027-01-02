import 'models.dart';

/// What the site switches on for the app. A site older than 1.7 has none of it, and the app then hides these parts.
class Config {
  final bool on, picks, comments, quiz, compare;
  final int points;
  final List<String> ranks;
  final AdPlan ads;
  /// The Firebase project of the site: four public numbers, or nothing.
  final Map<String, String> push;
  const Config.none() : on = false, picks = false, comments = false, quiz = false, compare = false, points = 10, ranks = const [], ads = const AdPlan.none(), push = const {};
  Config(Json j)
      : on = true, picks = yes(j['picks']), comments = yes(j['comments']), quiz = yes(j['quiz']), compare = yes(j['compare']), points = whole(j['points']), ranks = words(j['ranks']), ads = AdPlan(obj(j['ads'])), push = obj(j['push']).map((k, v) => MapEntry(k, str(v)));
}

class AdPlan {
  final bool on;
  final List<String> slots;
  final int every;
  final List<OwnAd> own;
  final String banner, list;
  const AdPlan.none() : on = false, slots = const [], every = 6, own = const [], banner = '', list = '';
  AdPlan(Json j) : on = yes(j['on']), slots = words(j['slots']), every = whole(j['every']) < 3 ? 6 : whole(j['every']), own = many(j['own'], OwnAd.new), banner = str(obj(j['admob'])['banner']), list = str(obj(j['admob'])['list']);
  /// The sponsor for a place: the higher its share, the more often. [turn] moves on with every place that is filled.
  OwnAd? pick(String slot, int turn) {
    if (!on || !slots.contains(slot)) return null;
    final l = [for (final a in own) if (a.slots.contains(slot)) a];
    final sum = l.fold(0, (s, a) => s + a.weight);
    if (sum < 1) return null;
    final step = const [7, 11, 13, 17].firstWhere((n) => sum % n != 0, orElse: () => 1); // a step that divides the sum would miss some of them for ever
    var at = turn * step % sum;
    for (final a in l) {
      at -= a.weight;
      if (at < 0) return a;
    }
    return l.last;
  }

  String unit(String slot) => !on || !slots.contains(slot) ? '' : slot == 'side' || slot == 'top' ? (banner.isEmpty ? list : banner) : (list.isEmpty ? banner : list);
}

class OwnAd {
  final int id, weight;
  final List<String> slots;
  final String image, title, text, button, name, url;
  OwnAd(Json j) : id = whole(j['id']), weight = whole(j['w']).clamp(1, 100), slots = words(j['slots']), image = str(j['img']), title = str(j['title']), text = str(j['text']), button = str(j['btn']), name = str(j['name']), url = str(j['url']);
}

class Sponsor {
  final String name, logo, url;
  Sponsor(Json j) : name = str(j['n']), logo = str(j['logo']), url = str(j['url']);
}

/// Who will win: the vote of this phone, and the shares once it has voted.
class Pick {
  final bool open;
  final int all, me, won, points;
  final List<int> share;
  Pick(Json j) : open = yes(j['open']), all = whole(j['all']), me = whole(j['me']), won = whole(j['won']), points = whole(j['points']), share = j['pct'] is List && (j['pct'] as List).length == 2 ? [for (final x in j['pct'] as List) whole(x)] : const [];
}

class Fan {
  final int place, right, all, points, quiz;
  final String id, name;
  Fan(Json j) : place = whole(j['pos']), right = whole(j['ok']), all = whole(j['all']), quiz = whole(j['quiz']), points = whole(j['pts']), id = str(j['id']), name = str(j['n'] ?? j['name']);
}

class Versus {
  final int all, a, b, none;
  final List<Match> matches;
  final Json ground;
  Versus(Json j) : all = whole(obj(j['n'])['all']), a = whole(obj(j['n'])['a']), b = whole(obj(j['n'])['b']), none = whole(obj(j['n'])['x']), matches = many(j['matches'], Match.new), ground = obj(j['ground']);
}

class Rank {
  final int place, team, player;
  final String name, sub, rating;
  final Team crest;
  Rank(Json j) : place = whole(j['pos']), team = whole(j['team']), player = whole(j['player']), name = str(j['n']), sub = str(j['sub']), rating = str(j['x']), crest = Team(j);
}
