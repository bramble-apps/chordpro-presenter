// Song part labels → drum sections, in English and French; unknown labels
// guessed from their order; the song's own overrides win.
import 'api.dart';

/// Lower case, no accents, no numbers, brackets or punctuation:
/// "Pré-refrain 2 (FR):" → "pre refrain".
String normalizeLabel(String label) {
  var s = label.toLowerCase();
  const accents = {
    'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u',
    'ç': 'c',
  };
  s = s.split('').map((c) => accents[c] ?? c).join();
  s = s.replaceAll(RegExp(r'\([^)]*\)'), ' ');
  s = s.replaceAll(RegExp(r'[^a-z]+'), ' ');
  return s.trim().replaceAll(RegExp(r' +'), ' ');
}

/// The section a label names (null: not a name the drummer knows).
DrumSection? sectionForLabel(String label) {
  final s = normalizeLabel(label);
  if (s.isEmpty) return null;
  final words = s.split(' ');
  bool has(String w) => words.contains(w);
  bool starts(String p) => s.startsWith(p);
  // Before "chorus" / "refrain": they contain it.
  if (starts('pre chorus') ||
      starts('prechorus') ||
      starts('pre refrain') ||
      starts('prerefrain') ||
      has('lift') ||
      has('channel') ||
      has('climb') ||
      has('build') ||
      has('montee')) {
    return DrumSection.preChorus;
  }
  if (starts('post chorus') || has('chorus') || has('refrain') || has('tag')) {
    return DrumSection.chorus;
  }
  if (has('verse') || has('couplet') || has('strophe') || has('vers')) {
    return DrumSection.verse;
  }
  if (has('bridge') || has('pont') || has('vamp')) return DrumSection.bridge;
  if (has('intro') || has('introduction') || has('prelude')) {
    return DrumSection.intro;
  }
  if (has('outro') ||
      has('fin') ||
      has('final') ||
      has('finale') ||
      has('ending') ||
      has('end') ||
      has('coda') ||
      has('conclusion')) {
    return DrumSection.outro;
  }
  if (has('instrumental') ||
      has('inst') ||
      has('solo') ||
      has('interlude') ||
      has('turnaround') ||
      has('riff')) {
    return DrumSection.instrumental;
  }
  if (has('breakdown') || has('break') || has('pause')) {
    return DrumSection.breakdown;
  }
  return null;
}

/// The drum parts of a song: [labels] are the parts' labels in order (empty
/// when the part has none), [contents] their lyrics (to tell unlabelled
/// repeats apart), [overrides] the song's own choices by part index.
List<DrumPart> drumPartsFor(
  List<String> labels, {
  List<String>? contents,
  Map<int, DrumSection> overrides = const {},
}) {
  final n = labels.length;
  final found = <DrumSection?>[for (final l in labels) sectionForLabel(l)];
  // Unknown parts are grouped: the same label (numbers aside), or for
  // unlabelled parts the same words.
  String key(int i) {
    final l = normalizeLabel(labels[i]);
    if (l.isNotEmpty) return 'l:$l';
    return 'c:${contents != null && i < contents.length ? contents[i].trim() : '#$i'}';
  }

  final guessed = <String, DrumSection>{};
  var verse = found.contains(DrumSection.verse);
  var chorus = found.contains(DrumSection.chorus);
  final counts = <String, int>{};
  for (var i = 0; i < n; i++) {
    if (found[i] == null) counts[key(i)] = (counts[key(i)] ?? 0) + 1;
  }
  for (var i = 0; i < n; i++) {
    if (found[i] != null) {
      if (found[i] == DrumSection.verse) verse = true;
      continue;
    }
    final k = key(i);
    if (guessed.containsKey(k)) continue;
    final repeated = (counts[k] ?? 0) > 1;
    final DrumSection s;
    if (!verse) {
      s = DrumSection.verse;
      verse = true;
    } else if (repeated && !chorus) {
      s = DrumSection.chorus;
      chorus = true;
    } else if (i == n - 1 && n > 2) {
      s = DrumSection.outro;
    } else if (chorus && !repeated) {
      s = DrumSection.bridge;
    } else {
      s = DrumSection.verse;
    }
    guessed[k] = s;
  }
  return [
    for (var i = 0; i < n; i++)
      if (overrides[i] != null)
        DrumPart(labels[i], overrides[i]!, DrumMatch.user)
      else if (found[i] != null)
        DrumPart(labels[i], found[i]!, DrumMatch.name)
      else
        DrumPart(labels[i], guessed[key(i)]!, DrumMatch.guessed),
  ];
}
