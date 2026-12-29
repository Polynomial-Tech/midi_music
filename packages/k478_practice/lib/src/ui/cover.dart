part of '../app.dart';

class _BrandMark extends StatelessWidget {
  const _BrandMark();
  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 24,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final height in [13.0, 22.0, 17.0, 10.0])
            Container(
              width: 3.5,
              height: height,
              decoration: BoxDecoration(
                color: _Ink.gold,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover();
  static const _ink = Color(0xFF201E19);
  static const _paper = Color(0xFFF2E2C5);

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: ColoredBox(
        color: _paper,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            final large = scale > 1.14 || w < 250;
            final titleSize = large ? 28.0 : w * .092;
            final text = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'W. A. MOZART',
                  semanticsLabel: '莫扎特',
                  style: TextStyle(
                    color: _ink,
                    fontFamily: 'Georgia',
                    fontSize: large ? 12 : w * .033,
                    letterSpacing: 1.7,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: large ? 14 : w * .050),
                Text(
                  '钢琴四重奏\nK.478',
                  style: TextStyle(
                    color: _ink,
                    fontFamily: 'Georgia',
                    fontFamilyFallback: const ['Songti SC', 'STSong'],
                    fontSize: titleSize,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.3,
                  ),
                ),
                SizedBox(height: large ? 14 : w * .063),
                Container(height: 1.4, width: 29, color: _ink),
                const SizedBox(height: 10),
                Text(
                  '第三乐章 · Rondo',
                  style: TextStyle(
                    color: _ink,
                    fontSize: large ? 15 : w * .0405,
                    letterSpacing: .1,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            );
            final illustration = RepaintBoundary(
              child: CustomPaint(
                painter: const _ConcertPoster(),
                size: Size(w, w * .655),
              ),
            );
            if (large) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                    child: text,
                  ),
                  ClipRect(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      heightFactor: .52,
                      child: illustration,
                    ),
                  ),
                ],
              );
            }
            return Stack(
              alignment: Alignment.centerLeft,
              children: [
                illustration,
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: w * .067,
                    vertical: w * .052,
                  ),
                  child: text,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 钢琴键盘和谐振弧线采用矢量绘制。纹理只在这个静态封面重绘时生成。
class _ConcertPoster extends CustomPainter {
  const _ConcertPoster();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 360, size.height / 236);
    final ink = Paint()..color = const Color(0xFF1C1D1C);
    final line = Paint()..style = PaintingStyle.stroke;
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 360, 236),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFF5E7CD), Color(0xFFEBD3AA)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(const Rect.fromLTWH(0, 0, 360, 236)),
    );
    canvas.drawCircle(
      const Offset(294, 82),
      72,
      Paint()..color = const Color(0xFFC95430),
    );
    for (int i = 0; i < 6; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(390, -57), radius: 171 + i * 5.8),
        .12,
        1.86,
        false,
        line
          ..strokeWidth = .65
          ..color = const Color(0x996F4D2B),
      );
    }
    // 斜切的三角钢琴外轮廓。
    canvas.drawPath(
      Path()
        ..moveTo(100, 242)
        ..cubicTo(143, 215, 194, 219, 215, 152)
        ..cubicTo(239, 73, 287, 166, 374, -17)
        ..lineTo(370, 246)
        ..close(),
      ink,
    );
    for (int i = 0; i < 17; i++) {
      canvas.drawCircle(
        const Offset(376, 274),
        68 + i * 4.7,
        line
          ..strokeWidth = .7
          ..color = const Color(0xAAE9B369),
      );
    }
    // 在两条收敛的边之间逐键插值，保持二黑键、三黑键的交替分组。
    Offset key(double index, double depth) {
      final t = (index / 20);
      final x = 1.5 * t - .5 * t * t;
      return Offset.lerp(
        Offset.lerp(const Offset(133, 256), const Offset(380, 18), x),
        Offset.lerp(const Offset(180, 317), const Offset(400, 40), x),
        depth,
      )!;
    }

    Path shape(double start, double end, double depth) {
      final a = key(start, 0),
          b = key(end, 0),
          c = key(end, depth),
          d = key(start, depth);
      return Path()..addPolygon([a, b, c, d], true);
    }

    final white = Paint()..color = const Color(0xFFFFF3DB);
    for (int i = 0; i < 20; i++) {
      canvas.drawPath(shape(i + .028, i + .966, 1), white);
    }
    for (int i = 1; i < 20; i++) {
      if (i % 7 == 3 || i % 7 == 0) continue;
      canvas.drawPath(shape(i - .27, i + .27, .59), ink);
    }
    // 同一设备每次绘制都有相同的纸纹。
    final random = math.Random(478);
    canvas.drawPoints(
      PointMode.points,
      List.generate(
        6900,
        (_) => Offset(random.nextDouble() * 360, random.nextDouble() * 236),
        growable: false,
      ),
      Paint()
        ..strokeWidth = .67
        ..color = const Color(0x266C441F),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ConcertPoster oldDelegate) => false;
}
