part of '../app.dart';

/// 弦乐起音密度来自本曲的 MIDI 事件。时间、标记和拖动始终使用谱面时间，
/// 改变练习速度不会改变一个位置所对应的乐句。
class _Timeline extends StatefulWidget {
  const _Timeline();
  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  PracticeRange? _shown;
  List<double> _bars = const [];
  double? _drag;

  List<double> _density(PracticeDesk desk) {
    const count = 63;
    final range = desk.range;
    final bins = List<int>.filled(count, 0);
    for (final track in desk.player.song!.tracks) {
      if (!k478AccompanimentTrackIndexes.contains(track.index)) continue;
      for (final note in track.notes) {
        final t = note.startTime;
        if (t < range.start || t >= range.end) continue;
        final i = ((t - range.start) / range.duration * count).floor();
        bins[math.min(i, count - 1)]++;
      }
    }
    final max = math.max(1, bins.reduce(math.max));
    return [for (final count in bins) math.sqrt(count / max)];
  }

  @override
  Widget build(BuildContext context) {
    final visible = TickerMode.valuesOf(context).enabled;
    final desk = visible
        ? context.watch<PracticeDesk>()
        : context.read<PracticeDesk>();
    final range = desk.range;
    if (_shown != range) {
      _shown = range;
      _bars = _density(desk);
      _drag = null;
    }
    final position = _drag == null
        ? desk.position
        : range.start + _drag! * range.duration;
    final fraction = (position - range.start) / range.duration;
    final cue = (range.cue - range.start) / range.duration;
    final piano = range.pianoEnters;
    final waiting = position < range.cue;
    final canSeek = desk.canEdit;
    final startLabel = piano ? '钢琴接入' : '弦乐进入';
    final hint = piano ? '先听弦乐' : '钢琴先奏';
    final secondsToCue = (range.cue - position) / desk.player.playbackSpeed;
    final afterCue = (position - range.cue) / desk.player.playbackSpeed;
    final String caption;
    if (desk.finished && _drag == null) {
      caption = desk.selection == 0 ? '乐章结束' : '已到段尾';
    } else if (!desk.automatic && waiting) {
      final next = piano ? '弹钢琴' : '弦乐进入';
      caption =
          '$hint · ${math.max(.1, secondsToCue).toStringAsFixed(1)} 秒后$next';
    } else if (!desk.automatic &&
        desk.player.isPlaying &&
        afterCue >= 0 &&
        afterCue < 1.5) {
      caption = piano ? '现在接入钢琴' : '弦乐进入';
    } else {
      final prefix = waiting ? '$hint · ' : '';
      caption = '$prefix${_time(range.cue.roundToDouble())} $startLabel';
    }
    final timer = Text(
      _time(position),
      style: _numbers.copyWith(
        fontSize: 46,
        height: 1.1,
        fontWeight: FontWeight.w500,
        letterSpacing: -1.1,
        color: _Ink.white,
      ),
    );
    final end = Text(
      '/  ${_time(range.end)}',
      style: _numbers.copyWith(color: _Ink.quiet, fontSize: 17),
    );
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _Ink.panel,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 17, 18, 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.4,
                child: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [timer, end],
                ),
              ),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, box) {
                  double ratio(Offset local) =>
                      (local.dx / box.maxWidth).clamp(0, 1).toDouble();
                  void jump(double by) =>
                      unawaited(desk.seek(fraction + by / range.duration));
                  String valueAt(double time) =>
                      '${_time(time.clamp(range.start, range.end).toDouble())} / ${_time(range.end)}';
                  return Semantics(
                    label: canSeek ? '播放位置' : '谱面进度',
                    value: valueAt(position),
                    increasedValue: canSeek && fraction < 1
                        ? valueAt(position + 1)
                        : null,
                    decreasedValue: canSeek && fraction > 0
                        ? valueAt(position - 1)
                        : null,
                    slider: canSeek,
                    onIncrease: canSeek && fraction < 1 ? () => jump(1) : null,
                    onDecrease: canSeek && fraction > 0 ? () => jump(-1) : null,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      onTapUp: canSeek
                          ? (d) => unawaited(desk.seek(ratio(d.localPosition)))
                          : null,
                      onHorizontalDragUpdate: canSeek
                          ? (d) =>
                                setState(() => _drag = ratio(d.localPosition))
                          : null,
                      onHorizontalDragCancel: canSeek
                          ? () => setState(() => _drag = null)
                          : null,
                      onHorizontalDragEnd: canSeek
                          ? (_) {
                              if (_drag != null) unawaited(desk.seek(_drag!));
                              setState(() => _drag = null);
                            }
                          : null,
                      child: CustomPaint(
                        size: Size(box.maxWidth, 64),
                        painter: _ActivityPainter(
                          _bars,
                          fraction,
                          cue,
                          canSeek,
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    CupertinoIcons.music_note,
                    size: 16,
                    color: _Ink.gold,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      caption,
                      style: _caption.copyWith(color: _Ink.gold),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivityPainter extends CustomPainter {
  const _ActivityPainter(this.bars, this.progress, this.cue, this.interactive);
  final List<double> bars;
  final double progress;
  final double cue;
  final bool interactive;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / bars.length;
    final cursor = progress * size.width;
    final y = size.height / 2;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = step * .53;
    for (final (i, value) in bars.indexed) {
      final x = step * (i + .5);
      final height = .5 + value * (y - 9);
      paint.color = x < cursor ? _Ink.gold : const Color(0xFF77746D);
      canvas.drawLine(Offset(x, y - height), Offset(x, y + height), paint);
    }
    final marker = cue * size.width;
    paint
      ..color = _Ink.gold
      ..strokeWidth = 1.25;
    canvas.drawLine(Offset(marker, 5), Offset(marker, size.height - 5), paint);
    canvas.drawCircle(Offset(marker, 5), 3, paint);
    paint
      ..color = _Ink.white
      ..strokeWidth = interactive ? 2.5 : 1.5;
    canvas.drawLine(Offset(cursor, 4), Offset(cursor, size.height - 4), paint);
    if (interactive) canvas.drawCircle(Offset(cursor, y), 6, paint);
  }

  @override
  bool shouldRepaint(_ActivityPainter old) =>
      old.progress != progress ||
      old.bars != bars ||
      old.cue != cue ||
      old.interactive != interactive;
}
