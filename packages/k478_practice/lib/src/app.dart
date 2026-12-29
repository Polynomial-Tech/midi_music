import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature, PointMode;

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'core/follow_mode_controller.dart';
import 'core/k478_player.dart';
import 'practice_desk.dart';

export 'practice_desk.dart' show isFollowTransportLocked;

part 'ui/controls.dart';
part 'ui/cover.dart';
part 'ui/rehearsal.dart';
part 'ui/score_page.dart';
part 'ui/timeline.dart';

class K478PracticeApp extends StatelessWidget {
  /// 测试可以替换音频与输入边界，生产入口使用内置播放器、CoreMIDI 与原有跟随会话。
  final PracticeDesk Function()? deskFactory;
  final TextScaler? textScalerOverride;

  const K478PracticeApp({super.key, this.textScalerOverride, this.deskFactory});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) =>
          deskFactory?.call() ?? PracticeDesk(player: K478PlayerController()),
      child: CupertinoApp(
        title: 'K.478 排练',
        debugShowCheckedModeBanner: false,
        theme: const CupertinoThemeData(
          brightness: Brightness.dark,
          primaryColor: _Ink.gold,
          scaffoldBackgroundColor: _Ink.base,
          barBackgroundColor: _Ink.base,
        ),
        builder: (context, child) {
          final override = textScalerOverride;
          if (override == null || child == null) {
            return child ?? const SizedBox.shrink();
          }
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: override),
            child: child,
          );
        },
        home: const _HomePage(),
      ),
    );
  }
}

void _open(BuildContext context, Widget page) {
  unawaited(
    Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => page)),
  );
}

class _HomePage extends StatefulWidget {
  const _HomePage();

  @override
  State<_HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<_HomePage> with WidgetsBindingObserver {
  late final PracticeDesk _desk;
  bool _inactive = false;

  @override
  void initState() {
    super.initState();
    _desk = context.read<PracticeDesk>();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_desk.prepare());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final inactive = state != AppLifecycleState.resumed;
    if (inactive && !_inactive) unawaited(_desk.suspend(background: true));
    _inactive = inactive;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view = context
        .select<
          PracticeDesk,
          ({
            PracticeMode mode,
            bool ready,
            bool busy,
            bool muted,
            String? error,
          })
        >(
          (d) => (
            mode: d.mode,
            ready: d.ready,
            busy: d.busy,
            muted: d.muted,
            error: d.loadError,
          ),
        );
    final following = view.mode == PracticeMode.follow;
    final pending = !view.ready && view.error == null;
    return _Screen(
      fullWidth: true,
      child: _PageBody(
        top: Row(
          children: [
            const _BrandMark(),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'K.478 排练',
                style: TextStyle(
                  fontSize: 19,
                  color: _Ink.white,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                ),
              ),
            ),
            _IconButton(
              label: '作品与使用说明',
              icon: CupertinoIcons.info_circle,
              onPressed: () => _open(context, const _AboutPage()),
            ),
          ],
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 6,
              children: [
                const Text('排练方式', style: _sectionTitle),
                if (view.ready)
                  view.muted
                      ? const _StatusDot('弦乐已静音', color: _Ink.quiet)
                      : const _StatusDot('弦乐已就绪', color: _Ink.mint),
                if (pending) const _StatusDot('正在准备弦乐', color: _Ink.quiet),
              ],
            ),
            const SizedBox(height: 5),
            _ModeRow(
              title: '跟随演奏',
              detail: '接上琴，弦乐随你变速',
              icon: CupertinoIcons.piano,
              selected: following,
              onTap: view.busy
                  ? null
                  : () => unawaited(_desk.selectMode(PracticeMode.follow)),
            ),
            const _Hairline(),
            _ModeRow(
              title: '固定速度',
              detail: '无需接琴，可选段慢练',
              icon: CupertinoIcons.metronome,
              selected: !following,
              onTap: view.busy
                  ? null
                  : () => unawaited(_desk.selectMode(PracticeMode.fixed)),
            ),
            if (view.error case final message?) _Note(message, error: true),
          ],
        ),
        foot: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Action(
              label: pending
                  ? '准备中'
                  : view.error != null
                  ? '重新载入'
                  : following
                  ? '进入 MIDI 排练'
                  : '进入定速排练',
              icon: view.error != null
                  ? CupertinoIcons.refresh
                  : CupertinoIcons.arrow_right,
              loading: pending,
              onPressed: pending || view.busy
                  ? null
                  : view.error != null
                  ? () => unawaited(_desk.prepare())
                  : () => _open(context, const _PracticePage()),
            ),
            const SizedBox(height: 8),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(vertical: 11),
              onPressed: () => _open(context, const _ScorePage()),
              child: const Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 9,
                children: [
                  Icon(CupertinoIcons.book, size: 20, color: _Ink.white),
                  Text(
                    '钢琴分谱',
                    style: TextStyle(
                      fontSize: 16,
                      color: _Ink.white,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    '9 页',
                    style: TextStyle(fontSize: 14, color: _Ink.quiet),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeRow extends StatelessWidget {
  const _ModeRow({
    required this.title,
    required this.detail,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String title;
  final String detail;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 680;
    return Semantics(
      selected: selected,
      child: CupertinoButton(
        alignment: Alignment.centerLeft,
        padding: EdgeInsets.symmetric(vertical: compact ? 9 : 16),
        onPressed: onTap,
        child: Row(
          children: [
            Container(
              decoration: BoxDecoration(
                color: selected ? _Ink.tint : _Ink.panel,
                borderRadius: BorderRadius.circular(13),
              ),
              width: 48,
              height: 48,
              alignment: Alignment.center,
              child: Icon(
                icon,
                size: 25,
                color: selected ? _Ink.gold : _Ink.quiet,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _Ink.white,
                      fontSize: 17,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(detail, style: _caption),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Icon(
              selected
                  ? CupertinoIcons.check_mark_circled_solid
                  : CupertinoIcons.circle,
              color: selected ? _Ink.gold : _Ink.faint,
              size: 23,
            ),
          ],
        ),
      ),
    );
  }
}

class _AboutPage extends StatelessWidget {
  const _AboutPage();

  @override
  Widget build(BuildContext context) {
    return _Screen(
      child: Column(
        children: [
          const _Nav(title: '作品与使用说明'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 40),
              children: [
                const Text('莫扎特 · 钢琴四重奏 K.478', style: _sectionTitle),
                const SizedBox(height: 10),
                const Text(
                  '第三乐章，G 大调回旋曲。你弹钢琴，手机播放小提琴、中提琴和大提琴声部。中提琴声部暂用小提琴音色。',
                  style: _body,
                ),
                const SizedBox(height: 30),
                const Text('连接电子琴', style: _sectionTitle),
                const SizedBox(height: 10),
                const Text(
                  '先用 USB 把支持 MIDI 的电子琴直连 iPhone，再开始跟随。钢琴由琴本身发声。使用蓝牙琴时，请在演奏台内打开系统配对界面。蓝牙连接仍在测试。',
                  style: _body,
                ),
                const SizedBox(height: 26),
                const Text('听到第一声弦乐', style: _sectionTitle),
                const SizedBox(height: 10),
                const Text(
                  '开头由钢琴独奏，原速约 11 秒后弦乐加入。想先听伴奏，可以选固定速度，切到「先听弦乐，再接钢琴」。',
                  style: _body,
                ),
                const SizedBox(height: 26),
                const Text('阅读分谱', style: _sectionTitle),
                const SizedBox(height: 10),
                const Text(
                  '这里是原谱第 13 至 21 页。左右滑动翻页，双指缩放，放大时可拖动看谱。翻页不会改变播放位置。',
                  style: _body,
                ),
                const SizedBox(height: 24),
                const _Hairline(),
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  onPressed: () => _open(context, const _NoticesPage()),
                  child: const Row(
                    children: [
                      Expanded(child: Text('第三方通知')),
                      Icon(CupertinoIcons.chevron_forward, size: 16),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NoticesPage extends StatefulWidget {
  const _NoticesPage();
  @override
  State<_NoticesPage> createState() => _NoticesPageState();
}

class _NoticesPageState extends State<_NoticesPage> {
  Future<String> _load() => rootBundle.loadString(
    'packages/k478_practice/assets/legal/third_party_notices.txt',
  );
  late Future<String> _text = _load();
  @override
  Widget build(BuildContext context) {
    return _Screen(
      child: Column(
        children: [
          const _Nav(title: '第三方通知'),
          Expanded(
            child: FutureBuilder<String>(
              future: _text,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: CupertinoButton(
                      onPressed: () => setState(() => _text = _load()),
                      child: const Text('载入失败，点此重试'),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CupertinoActivityIndicator());
                }
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(22),
                  child: Text(snapshot.requireData, style: _body),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

String _followStateLabel(FollowModeState state) => switch (state) {
  FollowModeState.idle => '未开始',
  FollowModeState.following => '跟随中',
  FollowModeState.waitingForOnset => '等待下一起拍',
};

/// USB 状态面板的唯一展示规则；会话存在不代表设备仍然连接。
({String label, bool healthy}) midiConnectionPresentation({
  required bool sessionActive,
  required bool isConnected,
  String? primaryDeviceName,
  required FollowModeState followState,
  bool waitingForPiano = false,
  bool locating = false,
}) {
  if (!sessionActive) {
    return (label: '尚未开始 MIDI 跟随', healthy: false);
  }
  if (!isConnected) {
    return (label: 'CoreMIDI · 未检测到设备', healthy: false);
  }
  return (
    label:
        '${primaryDeviceName ?? 'CoreMIDI 设备'} · ${locating
            ? '正在定位'
            : waitingForPiano
            ? '等待起奏'
            : _followStateLabel(followState)}',
    healthy: true,
  );
}
