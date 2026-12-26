// Generates a deterministic Markdown vault for performance measurements.
// Usage: dart run tool/bench/generate_vault.dart [--count 1000] [--out /tmp/graphink_bench]
import 'dart:io';
import 'dart:math';

void main(List<String> args) {
  var count = 1000;
  var outPath = '${Directory.systemTemp.path}/graphink_bench_vault';
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--count' && i + 1 < args.length) {
      count = int.parse(args[i + 1]);
      i++;
    } else if (args[i] == '--out' && i + 1 < args.length) {
      outPath = args[i + 1];
      i++;
    }
  }
  final out = Directory(outPath);
  out.createSync(recursive: true);
  final random = Random(42);
  const folders = ['Hukuk', 'Anayasa', 'Borclar', 'Notlar', 'Arsiv'];
  final topics = <String>[
    for (var i = 0; i < count; i++) 'Konu ${i.toString().padLeft(5, '0')}',
  ];
  for (var i = 0; i < count; i++) {
    final folder = folders[i % folders.length];
    final dir = Directory('$outPath/$folder')..createSync(recursive: true);
    final title = topics[i];
    final linkCount = 2 + random.nextInt(4);
    final links = <String>[];
    for (var j = 0; j < linkCount; j++) {
      final target = topics[random.nextInt(count)];
      if (target == title) continue;
      links.add('[[$target]]');
    }
    final tags = i % 7 == 0 ? 'tags:\n  - hukuk/anayasa\n' : '';
    final body = StringBuffer()
      ..writeln('---')
      ..writeln('title: $title')
      ..write(tags)
      ..writeln('---')
      ..writeln('# $title')
      ..writeln()
      ..writeln('Bu bir performans ölçüm notudur. İlişkiler: ${links.join(', ')}.')
      ..writeln()
      ..writeln('## Ayrıntı')
      ..writeln()
      ..writeln('Paragraf ${List<String>.filled(20, 'metin').join(' ')}');
    File('${dir.path}/$title.md').writeAsStringSync(body.toString());
  }
  stdout.writeln('Generated $count notes at $outPath');
}
