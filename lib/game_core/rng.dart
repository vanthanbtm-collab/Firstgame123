/// Pure Dart deterministic PRNG (Mulberry32) and FNV-1a 32-bit hashing.
///
/// Zero Flutter / Flame dependencies.
library;

/// Exact 32-bit signed/unsigned low-half multiplication safe on both Dart VM
/// and JS/Web runtimes.
int _imul32(int a, int b) {
  final int aHi = (a >>> 16) & 0xFFFF;
  final int aLo = a & 0xFFFF;
  final int bHi = (b >>> 16) & 0xFFFF;
  final int bLo = b & 0xFFFF;
  return ((aLo * bLo) + (((aHi * bLo + aLo * bHi) & 0xFFFF) << 16)) &
      0xFFFFFFFF;
}

/// Computes the 32-bit FNV-1a hash over a sequence of unsigned byte values.
int fnv1a32Bytes(Iterable<int> bytes) {
  int hash = 0x811C9DC5;
  for (final int byte in bytes) {
    hash ^= byte & 0xFF;
    hash = _imul32(hash, 0x01000193);
  }
  return hash & 0xFFFFFFFF;
}

/// Computes the 32-bit FNV-1a hash of a UTF-16 code-unit string.
int fnv1a32String(String input) {
  final List<int> bytes = <int>[];
  for (int i = 0; i < input.length; i++) {
    final int unit = input.codeUnitAt(i);
    bytes.add(unit & 0xFF);
    if (unit > 0xFF) {
      bytes.add((unit >>> 8) & 0xFF);
    }
  }
  return fnv1a32Bytes(bytes);
}

/// Computes a deterministic 32-bit FNV-1a seed from `(levelNumber, seed)` and
/// an optional internal retry `subSeed`.
int fnv1a32(int levelNumber, int seed, {int subSeed = 0}) {
  final List<int> bytes = <int>[
    levelNumber & 0xFF,
    (levelNumber >>> 8) & 0xFF,
    (levelNumber >>> 16) & 0xFF,
    (levelNumber >>> 24) & 0xFF,
    seed & 0xFF,
    (seed >>> 8) & 0xFF,
    (seed >>> 16) & 0xFF,
    (seed >>> 24) & 0xFF,
    subSeed & 0xFF,
    (subSeed >>> 8) & 0xFF,
    (subSeed >>> 16) & 0xFF,
    (subSeed >>> 24) & 0xFF,
  ];
  return fnv1a32Bytes(bytes);
}

/// Deterministic Mulberry32 pseudorandom number generator.
class Mulberry32 {
  int _state;

  /// Creates a generator directly from a 32-bit integer [seed].
  Mulberry32(int seed) : _state = seed & 0xFFFFFFFF;

  /// Creates a generator seeded deterministically via `fnv1a32(levelNumber, seed)`.
  factory Mulberry32.fromLevel({
    required int levelNumber,
    required int seed,
    int subSeed = 0,
  }) {
    return Mulberry32(fnv1a32(levelNumber, seed, subSeed: subSeed));
  }

  /// Returns the next unsigned 32-bit integer in `[0, 2^32 - 1]`.
  int nextUint32() {
    _state = (_state + 0x6D2B79F5) & 0xFFFFFFFF;
    int t = _state;
    t = _imul32(t ^ (t >>> 15), t | 1);
    t = (t ^ ((t + _imul32(t ^ (t >>> 7), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    return (t ^ (t >>> 14)) & 0xFFFFFFFF;
  }

  /// Returns a double uniformly distributed in `[0.0, 1.0)`.
  double nextDouble() => nextUint32() / 0x100000000;

  /// Returns an integer uniformly distributed in `[0, max)`.
  int nextInt(int max) {
    if (max <= 0) {
      throw ArgumentError.value(max, 'max', 'Must be greater than 0');
    }
    return nextUint32() % max;
  }

  /// Returns `true` with probability [trueProbability] in `[0.0, 1.0]`.
  bool nextBool([double trueProbability = 0.5]) {
    return nextDouble() < trueProbability;
  }

  /// Picks a single element from a non-empty [list].
  T pick<T>(List<T> list) {
    if (list.isEmpty) {
      throw ArgumentError('Cannot pick from an empty list');
    }
    return list[nextInt(list.length)];
  }

  /// Performs an in-place Fisher-Yates shuffle on [list].
  void shuffle<T>(List<T> list) {
    for (int i = list.length - 1; i > 0; i--) {
      final int j = nextInt(i + 1);
      final T tmp = list[i];
      list[i] = list[j];
      list[j] = tmp;
    }
  }
}
