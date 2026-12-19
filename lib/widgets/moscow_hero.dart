import 'package:material_ui/material_ui.dart';

import 'place_card.dart';

class MoscowHero extends StatelessWidget {
  const MoscowHero({super.key, required this.onExplore, required this.onAbout});
  final VoidCallback onExplore, onAbout;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth > 760;
      return SizedBox(
        height: wide ? 650 : 600,
        child: Stack(
          children: [
            Positioned.fill(
              child: ClipPath(
                clipper: _RiverEdge(),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      'assets/images/moscow-river.jpg',
                      fit: BoxFit.cover,
                      alignment: wide
                          ? const Alignment(.2, .3)
                          : const Alignment(.55, .15),
                      errorBuilder: (_, error, stack) =>
                          const ColoredBox(color: forest),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xED092F34),
                            Color(0xAF0A363A),
                            Color(0x1926443B),
                          ],
                          stops: [0, .48, 1],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: wide ? 52 : 24,
              right: wide ? 52 : 24,
              top: 26,
              child: Row(
                children: [
                  const Icon(
                    Icons.spa_outlined,
                    color: Color(0xFFDCE4BE),
                    size: 27,
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'quietly',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      letterSpacing: -.8,
                      fontWeight: FontWeight.w500,
                      height: 1.15,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: onAbout,
                    child: const Text(
                      'О гиде',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: wide ? 64 : 28,
              right: wide ? 80 : 28,
              top: wide ? 160 : 154,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 31,
                    height: 2,
                    color: const Color(0xFFCEE0AF),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Город.\nВ своём темпе.',
                    style: TextStyle(
                      color: const Color(0xFFF9FAF0),
                      fontSize: wide ? 64 : 43,
                      fontWeight: FontWeight.w400,
                      height: 1.03,
                      letterSpacing: -2.2,
                    ),
                  ),
                  const SizedBox(height: 23),
                  const SizedBox(
                    width: 325,
                    child: Text(
                      'Кофе, парки и прогулки у воды.\nВаш маршрут — ваше настроение.',
                      style: TextStyle(
                        color: Color(0xFFD5E1DA),
                        fontSize: 15,
                        height: 1.7,
                      ),
                    ),
                  ),
                  const SizedBox(height: 25),
                  FilledButton.tonalIcon(
                    onPressed: onExplore,
                    icon: const Icon(Icons.explore_outlined, size: 18),
                    label: const Text('Найти свой маршрут'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFDCE7B2),
                      foregroundColor: forest,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 21,
                        vertical: 17,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _RiverEdge extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..lineTo(0, s.height * .88)
    ..cubicTo(
      s.width * .07,
      s.height * .91,
      s.width * .10,
      s.height * .85,
      s.width * .17,
      s.height * .88,
    )
    ..cubicTo(
      s.width * .25,
      s.height * .91,
      s.width * .27,
      s.height * .97,
      s.width * .37,
      s.height * .93,
    )
    ..cubicTo(
      s.width * .48,
      s.height * .90,
      s.width * .47,
      s.height * .98,
      s.width * .59,
      s.height * .96,
    )
    ..cubicTo(
      s.width * .68,
      s.height * .94,
      s.width * .70,
      s.height * .88,
      s.width * .80,
      s.height * .90,
    )
    ..cubicTo(
      s.width * .91,
      s.height * .93,
      s.width * .95,
      s.height * .82,
      s.width,
      s.height * .86,
    )
    ..lineTo(s.width, 0)
    ..close();
  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
