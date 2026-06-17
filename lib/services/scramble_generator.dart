import 'dart:math';

class ScrambleGenerator {
  ScrambleGenerator({Random? random}) : _random = random ?? Random();

  final Random _random;
  final List<String> _faces = const ['R', 'L', 'U', 'D', 'F', 'B'];
  final List<String> _suffixes = const ['', "'", '2'];

  String generate({int length = 20}) {
    final moves = <String>[];
    String? lastFace;

    while (moves.length < length) {
      final face = _faces[_random.nextInt(_faces.length)];
      if (face == lastFace) continue;

      lastFace = face;
      moves.add('$face${_suffixes[_random.nextInt(_suffixes.length)]}');
    }

    return moves.join(' ');
  }
}
