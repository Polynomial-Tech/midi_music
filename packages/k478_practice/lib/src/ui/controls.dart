part of '../app.dart';

abstract final class _Ink {
  static const base = Color(0xFF151515);
  static const panel = Color(0xFF252525);
  static const raised = Color(0xFF393939);
  static const tint = Color(0xFF382E22);
  static const gold = Color(0xFFF2C889);
  static const white = Color(0xFFF6F3EC);
  static const quiet = Color(0xFFB0AFA9);
  static const faint = Color(0xFF77766F);
  static const line = Color(0xFF383837);
  static const mint = Color(0xFF8FD4AE);
  static const error = Color(0xFFFFAC95);
}

const _sectionTitle = TextStyle(
  fontSize: 19,
  fontWeight: FontWeight.w600,
  color: _Ink.white,
  height: 1.3,
);
const _caption = TextStyle(
  fontSize: 14,
  color: _Ink.quiet,
  height: 1.4,
  letterSpacing: 0,
);
const _body = TextStyle(
  fontSize: 16,
  color: _Ink.white,
  height: 1.55,
  letterSpacing: 0,
);
const _numbers = TextStyle(
  fontFeatures: [FontFeature.tabularFigures()],
  letterSpacing: 0,
);

String _time(double seconds) {
  final whole = (seconds + .001).floor();
  return '${(whole ~/ 60).toString().padLeft(2, '0')}:${(whole % 60).toString().padLeft(2, '0')}';
}

class _Screen extends StatelessWidget {
  const _Screen({required this.child, this.fullWidth = false});
  final Widget child;
  final bool fullWidth;
  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: fullWidth ? double.infinity : 600,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 小屏和辅助功能字号使用同一套内容，自然滚动，不挤压文字。
class _PageBody extends StatelessWidget {
  const _PageBody({
    required this.top,
    required this.content,
    required this.foot,
  });
  final Widget top;
  final Widget content;
  final Widget foot;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, size) {
        final compact = size.maxHeight < 650;
        final wide =
            size.maxWidth >= 560 &&
            size.maxWidth > size.maxHeight &&
            MediaQuery.textScalerOf(context).scale(16) < 20;
        const cover = _Cover();
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: size.maxHeight),
            child: Padding(
              padding: EdgeInsets.fromLTRB(22, 6, 22, compact ? 4 : 10),
              child: wide
                  ? Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [top, const SizedBox(height: 8), cover],
                          ),
                        ),
                        const SizedBox(width: 24),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              content,
                              const SizedBox(height: 10),
                              foot,
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        top,
                        Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: compact ? 8 : 20,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              cover,
                              SizedBox(height: compact ? 12 : 26),
                              content,
                            ],
                          ),
                        ),
                        foot,
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _Nav extends StatelessWidget {
  const _Nav({required this.title, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.35,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          children: [
            _IconButton(
              label: '返回',
              icon: CupertinoIcons.chevron_back,
              onPressed: () => Navigator.maybePop(context),
            ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: _Ink.white,
                  ),
                ),
              ),
            ),
            trailing ?? const SizedBox(width: 44),
          ],
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.loading = false,
    this.compact = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool loading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = onPressed == null ? _Ink.quiet : _Ink.base;
    return CupertinoButton(
      onPressed: onPressed,
      minimumSize: Size(44, compact ? 46 : 58),
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: compact ? 9 : 14),
      color: _Ink.gold,
      disabledColor: _Ink.panel,
      borderRadius: BorderRadius.circular(16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading)
            const CupertinoActivityIndicator()
          else
            Icon(icon, size: 20, color: color),
          const SizedBox(width: 9),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: color,
                letterSpacing: .2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IconButton extends StatelessWidget {
  const _IconButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.color = _Ink.white,
    this.caption,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color color;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final filled = caption != null;
    final dimension = filled ? 56.0 : 44.0;
    final ink = onPressed == null ? _Ink.faint : color;
    return CupertinoButton(
      minimumSize: Size.square(dimension),
      padding: EdgeInsets.zero,
      color: filled ? _Ink.panel : null,
      disabledColor: filled ? _Ink.panel : const Color(0x00000000),
      borderRadius: BorderRadius.circular(15),
      onPressed: onPressed,
      child: filled
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: ink),
                const SizedBox(height: 3),
                Text(
                  caption!,
                  semanticsLabel: label,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                    color: ink,
                  ),
                ),
              ],
            )
          : Icon(icon, size: 23, color: ink, semanticLabel: label),
    );
  }
}

class _Hairline extends StatelessWidget {
  const _Hairline();
  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: _Ink.line,
    child: SizedBox(height: 1, width: double.infinity),
  );
}

class _StatusDot extends StatelessWidget {
  const _StatusDot(this.text, {required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      DecoratedBox(
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: const SizedBox.square(dimension: 7),
      ),
      const SizedBox(width: 7),
      Flexible(
        child: Text(text, style: _caption.copyWith(color: color)),
      ),
    ],
  );
}

class _Note extends StatelessWidget {
  const _Note(this.message, {this.error = false});
  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(
          message,
          style: _caption.copyWith(color: error ? _Ink.error : _Ink.quiet),
        ),
      ),
    );
  }
}
