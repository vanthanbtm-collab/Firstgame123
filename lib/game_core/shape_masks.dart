import '../contracts/game_contracts.dart';

/// Parses an ASCII grid into a [ShapeMask].
///
/// Legend:
/// - `.` or space: empty cell
/// - `#`: active arrow cell
/// - `1`..`9`, `A`..`Z`: active arrow cell that is also an ordered `starNode`
///   (connected sequentially on level completion in ascending order `1..9, A..Z`).
ShapeMask parseAsciiShapeMask({
  required String maskId,
  required String title,
  required String category,
  required String funFact,
  required List<String> rows,
}) {
  if (rows.isEmpty) {
    throw ArgumentError.value(rows, 'rows', 'Mask grid cannot be empty');
  }
  final int height = rows.length;
  final int width = rows.fold<int>(
    0,
    (int maxW, String row) => row.length > maxW ? row.length : maxW,
  );
  final Set<GridPoint> activeCells = <GridPoint>{};
  final Map<int, GridPoint> orderedStars = <int, GridPoint>{};

  for (int y = 0; y < height; y++) {
    final String row = rows[y];
    for (int x = 0; x < row.length; x++) {
      final String ch = row[x];
      if (ch == '.' || ch == ' ') {
        continue;
      }
      final GridPoint point = GridPoint(x, y);
      activeCells.add(point);
      if (ch != '#') {
        final int order = _starOrder(ch);
        if (order < 0) {
          throw ArgumentError('Invalid ASCII mask character "$ch" in $maskId');
        }
        orderedStars[order] = point;
      }
    }
  }

  final List<int> sortedKeys = orderedStars.keys.toList()..sort();
  final List<GridPoint> starNodes = List<GridPoint>.unmodifiable(
    sortedKeys.map((int k) => orderedStars[k]!),
  );

  return ShapeMask(
    maskId: maskId,
    title: title,
    category: category,
    funFact: funFact,
    width: width,
    height: height,
    activeCells: Set<GridPoint>.unmodifiable(activeCells),
    starNodes: starNodes,
  );
}

int _starOrder(String ch) {
  final int code = ch.codeUnitAt(0);
  if (code >= 0x31 && code <= 0x39) {
    // '1'..'9' -> 1..9
    return code - 0x30;
  }
  if (code >= 0x41 && code <= 0x5A) {
    // 'A'..'Z' -> 10..35
    return 10 + (code - 0x41);
  }
  return -1;
}

/// Curated catalog of 20 ASCII-grid [ShapeMask] definitions:
/// - 10 Constellations
/// - 5 Landmarks
/// - 5 Retro Icons
///
/// Every active cell shares a row or column with at least one other active
/// cell so every mask supports both approachable openers and deep boss puzzles.
abstract final class ShapeMasks {
  static const String categoryConstellation = 'constellation';
  static const String categoryLandmark = 'landmark';
  static const String categoryRetro = 'retro';

  // ---------------------------------------------------------------------------
  // 10 Constellations
  // ---------------------------------------------------------------------------

  static final ShapeMask orion = parseAsciiShapeMask(
    maskId: 'constellation_orion',
    title: 'Orion',
    category: categoryConstellation,
    funFact: 'Orion is recognizable worldwide by its three bright belt stars pointing toward Sirius.',
    rows: const <String>[
      '..1###2..',
      '..#...#..',
      '..##.##..',
      '...345...',
      '..##.##..',
      '..#...#..',
      '.6#####7.',
    ],
  );

  static final ShapeMask ursaMajor = parseAsciiShapeMask(
    maskId: 'constellation_ursa_major',
    title: 'Ursa Major',
    category: categoryConstellation,
    funFact: 'Two outer bowl stars of Ursa Major point almost directly toward Polaris, the North Star.',
    rows: const <String>[
      '1###.....',
      '...2###..',
      '.....3###',
      '.....#..#',
      '.....4##5',
      '.....#..#',
      '.....7##6',
    ],
  );

  static final ShapeMask cassiopeia = parseAsciiShapeMask(
    maskId: 'constellation_cassiopeia',
    title: 'Cassiopeia',
    category: categoryConstellation,
    funFact: 'Cassiopeia forms a distinct W shape in the northern sky and stays visible all year.',
    rows: const <String>[
      '1##...##5',
      '#.#...#.#',
      '#.###.#.#',
      '.2#3#4#..',
      '..#.#.#..',
      '..#####..',
    ],
  );

  static final ShapeMask cygnus = parseAsciiShapeMask(
    maskId: 'constellation_cygnus',
    title: 'Cygnus',
    category: categoryConstellation,
    funFact: 'Cygnus is known as the Northern Cross and flies right along the plane of the Milky Way.',
    rows: const <String>[
      '...1#....',
      '...##....',
      '2##3###4.',
      '...##....',
      '...##....',
      '...##....',
      '...5#....',
    ],
  );

  static final ShapeMask leo = parseAsciiShapeMask(
    maskId: 'constellation_leo',
    title: 'Leo',
    category: categoryConstellation,
    funFact: 'Leo contains Regulus, one of the brightest stars in the night sky, marking the lion’s heart.',
    rows: const <String>[
      '..1###2..',
      '.##...##.',
      '.3#......',
      '.##4####5',
      '..#....#.',
      '..6#####7',
    ],
  );

  static final ShapeMask scorpius = parseAsciiShapeMask(
    maskId: 'constellation_scorpius',
    title: 'Scorpius',
    category: categoryConstellation,
    funFact: 'Antares, a red supergiant hundreds of times wider than the Sun, glows at the heart of Scorpius.',
    rows: const <String>[
      '1##2##...',
      '.#..##...',
      '.#..3##..',
      '....##...',
      '....4##..',
      '...##.#..',
      '..5###6#7',
    ],
  );

  static final ShapeMask lyra = parseAsciiShapeMask(
    maskId: 'constellation_lyra',
    title: 'Lyra',
    category: categoryConstellation,
    funFact: 'Lyra is home to Vega, a brilliant blue-white star that served as the North Star 14,000 years ago.',
    rows: const <String>[
      '..1###...',
      '..#..#...',
      '..2###3..',
      '..#...#..',
      '..#...#..',
      '..5###4..',
    ],
  );

  static final ShapeMask pegasus = parseAsciiShapeMask(
    maskId: 'constellation_pegasus',
    title: 'Pegasus',
    category: categoryConstellation,
    funFact: 'The Great Square of Pegasus acts as an autumn signpost guiding stargazers toward the Andromeda Galaxy.',
    rows: const <String>[
      '1###2....',
      '#...#....',
      '#...#....',
      '4###3###5',
      '#...#...#',
      '6###....7',
    ],
  );

  static final ShapeMask draco = parseAsciiShapeMask(
    maskId: 'constellation_draco',
    title: 'Draco',
    category: categoryConstellation,
    funFact: 'Draco winds between the Big and Little Dippers and holds Thuban, the Pole Star of ancient Egypt.',
    rows: const <String>[
      '1###2....',
      '#...#....',
      '###3###..',
      '......#..',
      '..5###4..',
      '..#......',
      '..6####7.',
    ],
  );

  static final ShapeMask gemini = parseAsciiShapeMask(
    maskId: 'constellation_gemini',
    title: 'Gemini',
    category: categoryConstellation,
    funFact: 'Gemini’s twin stars Castor and Pollux shine side by side, though Castor is actually a six-star system.',
    rows: const <String>[
      '.1####2..',
      '.#....#..',
      '.3####4..',
      '.#....#..',
      '.#....#..',
      '.5####6..',
    ],
  );

  // ---------------------------------------------------------------------------
  // 5 Landmarks
  // ---------------------------------------------------------------------------

  static final ShapeMask eiffelTower = parseAsciiShapeMask(
    maskId: 'landmark_eiffel_tower',
    title: 'Eiffel Tower',
    category: categoryLandmark,
    funFact: 'Thermal expansion makes the iron Eiffel Tower grow up to 15 centimeters taller on hot summer days.',
    rows: const <String>[
      '...1#....',
      '...##....',
      '..2##3...',
      '..####...',
      '.4####5..',
      '.##..##..',
      '6##..##7.',
    ],
  );

  static final ShapeMask mountFuji = parseAsciiShapeMask(
    maskId: 'landmark_mount_fuji',
    title: 'Mount Fuji',
    category: categoryLandmark,
    funFact: 'Mount Fuji’s symmetrical volcanic cone rises 3,776 meters and has inspired centuries of Japanese woodblock art.',
    rows: const <String>[
      '...1##2..',
      '..#####..',
      '..#####..',
      '.3#####4.',
      '.#######.',
      '5#######6',
    ],
  );

  static final ShapeMask greatPyramid = parseAsciiShapeMask(
    maskId: 'landmark_great_pyramid',
    title: 'Great Pyramid',
    category: categoryLandmark,
    funFact: 'The Great Pyramid of Giza remained the tallest human-made structure on Earth for more than 3,800 years.',
    rows: const <String>[
      '....1#...',
      '...###...',
      '..2###3..',
      '..#####..',
      '.#######.',
      '4#######5',
    ],
  );

  static final ShapeMask lighthouse = parseAsciiShapeMask(
    maskId: 'landmark_lighthouse',
    title: 'Lighthouse',
    category: categoryLandmark,
    funFact: 'Classic coastal lighthouses use Fresnel lenses to bend lamp light into beams visible over 20 miles away.',
    rows: const <String>[
      '..1###2..',
      '...###...',
      '..3###4..',
      '..#####..',
      '..#####..',
      '.#######.',
      '.5#####6.',
    ],
  );

  static final ShapeMask toriiGate = parseAsciiShapeMask(
    maskId: 'landmark_torii_gate',
    title: 'Torii Gate',
    category: categoryLandmark,
    funFact: 'Traditional torii gates mark the peaceful threshold between the everyday world and sacred Shinto grounds.',
    rows: const <String>[
      '1#######2',
      '.#######.',
      '..#...#..',
      '.3#####4.',
      '..#...#..',
      '..#...#..',
      '..5...6..',
    ],
  );

  // ---------------------------------------------------------------------------
  // 5 Retro Icons
  // ---------------------------------------------------------------------------

  static final ShapeMask spaceInvader = parseAsciiShapeMask(
    maskId: 'retro_space_invader',
    title: 'Space Invader',
    category: categoryRetro,
    funFact: 'Early arcade pixel sprites were designed on graph paper to maximize character within just a few bytes.',
    rows: const <String>[
      '.1#...#2.',
      '..#####..',
      '.#######.',
      '##.###.##',
      '3#######4',
      '.#.#.#.#.',
      '.5#...#6.',
    ],
  );

  static final ShapeMask pixelHeart = parseAsciiShapeMask(
    maskId: 'retro_pixel_heart',
    title: 'Pixel Heart',
    category: categoryRetro,
    funFact: 'The pixelated heart became gaming’s universal symbol for extra lives during the 8-bit console era.',
    rows: const <String>[
      '.1##.##2.',
      '#########',
      '3#######4',
      '.#######.',
      '..#####..',
      '...#5#...',
    ],
  );

  static final ShapeMask rocketShip = parseAsciiShapeMask(
    maskId: 'retro_rocket_ship',
    title: 'Rocket Ship',
    category: categoryRetro,
    funFact: 'Retro vector space shooters relied on crisp geometric rockets that stayed razor-sharp on CRT screens.',
    rows: const <String>[
      '...1#....',
      '..####...',
      '..####...',
      '.2####3..',
      '.######..',
      '4##..##5.',
      '##....##.',
    ],
  );

  static final ShapeMask starCrown = parseAsciiShapeMask(
    maskId: 'retro_crown',
    title: 'Star Crown',
    category: categoryRetro,
    funFact: 'High-score crowns rewarded players who mastered arcade loops and claimed the top spot on cabinet leaderboards.',
    rows: const <String>[
      '1#..2#..3',
      '##..##..#',
      '###.##.##',
      '#########',
      '#########',
      '4#######5',
    ],
  );

  static final ShapeMask hourglass = parseAsciiShapeMask(
    maskId: 'retro_hourglass',
    title: 'Hourglass',
    category: categoryRetro,
    funFact: 'Sandglasses once measured nautical speed at sea and later became iconic waiting cursors on classic desktops.',
    rows: const <String>[
      '1#######2',
      '.#######.',
      '..#####..',
      '...3#4...',
      '..#####..',
      '.#######.',
      '5#######6',
    ],
  );

  /// All 20 curated shape masks in canonical discovery order.
  static final List<ShapeMask> all = List<ShapeMask>.unmodifiable(<ShapeMask>[
    // 10 Constellations
    orion,
    ursaMajor,
    cassiopeia,
    cygnus,
    leo,
    scorpius,
    lyra,
    pegasus,
    draco,
    gemini,
    // 5 Landmarks
    eiffelTower,
    mountFuji,
    greatPyramid,
    lighthouse,
    toriiGate,
    // 5 Retro Icons
    spaceInvader,
    pixelHeart,
    rocketShip,
    starCrown,
    hourglass,
  ]);

  static final Map<String, ShapeMask> _byIdMap = <String, ShapeMask>{
    for (final ShapeMask mask in all) mask.maskId: mask,
  };

  /// Looks up a mask by its [maskId], returning `null` if unknown.
  static ShapeMask? byId(String maskId) => _byIdMap[maskId];

  /// Returns all masks matching [category].
  static List<ShapeMask> byCategory(String category) {
    return all.where((ShapeMask m) => m.category == category).toList();
  }

  /// Deterministically selects a mask for [levelNumber].
  ///
  /// Levels 1..20 walk through all 20 masks in canonical order. Subsequent
  /// 20-level cycles apply a coprime rotation (`+7 mod 20`) so every mask
  /// appears across both standard and boss levels over long play sessions.
  static ShapeMask forLevel(int levelNumber) {
    final int count = all.length;
    final int normalized = levelNumber >= 1 ? levelNumber - 1 : 0;
    final int cycle = normalized ~/ count;
    final int offset = normalized % count;
    final int index = (offset + cycle * 7) % count;
    return all[index];
  }
}
