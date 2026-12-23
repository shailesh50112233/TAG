import 'dart:convert';
import 'dart:io';
import 'package:tag/services/phrases.dart';

/// Writes the engine's word lists to a file, for checking them against
/// recorded audio on a computer: dart run tool/dump_grammar.dart out.json
void main(List<String> a) => File(a[0]).writeAsStringSync(jsonEncode({
      for (final l in ['en', 'hi']) l: Phrases.grammar(l),
      for (final l in ['en', 'hi']) 'media_$l': Phrases.overMedia(l),
    }));
