part of '../app.dart';

/// 仅展示 Rondo 对应的九页。翻页是独立的读谱操作，不推断与 MIDI 的小节映射。
class _ScorePage extends StatefulWidget {
  const _ScorePage({this.withTransport = false});
  final bool withTransport;

  @override
  State<_ScorePage> createState() => _ScorePageState();
}

class _ScorePageState extends State<_ScorePage> {
  static const _count = 9;
  late final PracticeDesk _desk = context.read<PracticeDesk>();
  late final PageController _pages = PageController(
    initialPage: _desk.scorePage,
  );
  final _zoom = TransformationController();
  bool _magnified = false;
  Size? _screen;

  void _go(int index) {
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 230),
      curve: Curves.easeOut,
    );
  }

  void _trackScale() {
    final matrix = _zoom.value;
    final scale = matrix.getMaxScaleOnAxis();
    final shift = matrix.getTranslation();
    final screen = _screen!;
    _desk.scoreView = (
      width: screen.width,
      height: screen.height,
      scale: scale,
      x: shift.x,
      y: shift.y,
    );
    final magnified = scale > 1.01;
    if (_magnified != magnified) setState(() => _magnified = magnified);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final screen = MediaQuery.sizeOf(context);
    if (screen == _screen) return;
    _screen = screen;
    // 同一视口返回时恢复正在读的位置，旋转后从该页开头按新宽度排版。
    final view = _desk.scoreView;
    final restore =
        view != null &&
        view.width == screen.width &&
        view.height == screen.height;
    _zoom.removeListener(_trackScale);
    _zoom.value = restore
        ? (Matrix4.identity()
            ..translateByDouble(view.x, view.y, 0, 1)
            ..scaleByDouble(view.scale, view.scale, 1, 1))
        : Matrix4.identity();
    if (!restore) _desk.scoreView = null;
    _magnified = restore && view.scale > 1.01;
    _zoom.addListener(_trackScale);
  }

  @override
  void dispose() {
    _pages.dispose();
    _zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = _desk.scorePage;
    return _Screen(
      fullWidth: true,
      child: LayoutBuilder(
        builder: (context, size) {
          final wide = size.maxWidth > size.maxHeight;
          final nav = _Nav(
            title: 'Rondo 钢琴声部 · ${page + 1}/$_count',
            trailing: _IconButton(
              label: _magnified ? '还原分谱' : '放大分谱',
              icon: _magnified
                  ? CupertinoIcons.zoom_out
                  : CupertinoIcons.zoom_in,
              onPressed: () {
                _zoom.value = _magnified
                    ? Matrix4.identity()
                    : (Matrix4.identity()..scaleByDouble(2, 2, 1, 1));
              },
            ),
          );
          final controls = Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _IconButton(
                label: '上一页',
                icon: CupertinoIcons.chevron_left,
                onPressed: page > 0 ? () => _go(page - 1) : null,
              ),
              if (!wide)
                Flexible(
                  child: widget.withTransport
                      ? const _ScoreStatus()
                      : Text(
                          _magnified ? '拖动看谱 · 点右上角还原' : '左右翻页 · 双指缩放',
                          style: _caption,
                          textAlign: TextAlign.center,
                        ),
                ),
              _IconButton(
                label: '下一页',
                icon: CupertinoIcons.chevron_right,
                onPressed: page < _count - 1 ? () => _go(page + 1) : null,
              ),
            ],
          );
          return Column(
            children: [
              if (wide)
                Row(
                  children: [
                    Expanded(child: nav),
                    SizedBox(width: 110, child: controls),
                  ],
                )
              else
                nav,
              Expanded(
                child: LayoutBuilder(
                  builder: (context, viewport) {
                    final height = wide
                        ? math.max(
                            viewport.maxHeight,
                            viewport.maxWidth * 2105 / 1488,
                          )
                        : viewport.maxHeight;
                    // 正常倍率下由内层 PageView 优先识别横向翻页，外层负责
                    // 纵向读谱和双指缩放。放大后只平移纸面，不误翻页。
                    return InteractiveViewer(
                      constrained: !wide,
                      panEnabled: _magnified || wide,
                      transformationController: _zoom,
                      minScale: 1,
                      maxScale: 4,
                      child: SizedBox(
                        width: viewport.maxWidth,
                        height: height,
                        child: PageView.builder(
                          controller: _pages,
                          itemCount: _count,
                          physics: _magnified
                              ? const NeverScrollableScrollPhysics()
                              : null,
                          onPageChanged: (index) {
                            final scale = _zoom.value.getMaxScaleOnAxis();
                            _zoom.value = Matrix4.identity()
                              ..scaleByDouble(scale, scale, 1, 1);
                            setState(() => _desk.scorePage = index);
                          },
                          itemBuilder: (context, index) => Center(
                            child: Image.asset(
                              'assets/scores/mozart_k478_piano_part/page-${index + 13}.png',
                              package: 'k478_practice',
                              fit: BoxFit.contain,
                              semanticLabel: '钢琴分谱第 ${index + 1} 页，共 $_count 页',
                              errorBuilder: (_, _, _) => const Padding(
                                padding: EdgeInsets.all(20),
                                child: Text(
                                  '谱页暂时无法载入，可以翻到其他页或返回排练。',
                                  style: _body,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (!wide)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 4,
                  ),
                  child: controls,
                ),
              if (widget.withTransport) const _Dock(compact: true),
            ],
          );
        },
      ),
    );
  }
}

class _ScoreStatus extends StatelessWidget {
  const _ScoreStatus();
  @override
  Widget build(BuildContext context) {
    final label = context.select<PracticeDesk, String>((d) {
      if (d.automatic) {
        if (!d.hasSession && !d.busy && !d.finished) return '从曲首跟随';
        return _FollowStatus._description(d).label;
      }
      if (d.finished) return '本段完成';
      final rate = d.player.playbackSpeed;
      final speed = rate == 1 ? '原速' : '$rate×';
      if (d.player.isPlaying && d.position < d.range.cue) {
        final seconds = ((d.range.cue - d.position) / rate).ceil();
        return '$seconds 秒后${d.range.pianoEnters ? '弹钢琴' : '弦乐进入'}';
      }
      return '$speed · ${_time(d.position)} / ${_time(d.range.end)}';
    });
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.4,
      child: Text(
        label,
        style: _caption.merge(_numbers),
        textAlign: TextAlign.center,
      ),
    );
  }
}
