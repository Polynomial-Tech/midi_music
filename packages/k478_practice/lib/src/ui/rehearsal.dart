part of '../app.dart';

class _PracticePage extends StatelessWidget {
  const _PracticePage();

  @override
  Widget build(BuildContext context) {
    final desk = context.read<PracticeDesk>();
    final automatic = context.select<PracticeDesk, bool>((d) => d.automatic);
    return PopScope<void>(
      onPopInvokedWithResult: (popped, _) {
        if (popped) unawaited(desk.suspend());
      },
      child: _Screen(
        child: Column(
          children: [
            _Nav(
              title: 'K.478 演奏台',
              trailing: _IconButton(
                label: '查看乐谱',
                icon: CupertinoIcons.book,
                color: _Ink.gold,
                onPressed: () =>
                    _open(context, const _ScorePage(withTransport: true)),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _ModeSelector(),
                    const SizedBox(height: 24),
                    if (automatic)
                      const _FollowStatus()
                    else
                      const _RangePicker(),
                    const SizedBox(height: 14),
                    const _Timeline(),
                    const SizedBox(height: 24),
                    if (automatic)
                      const _Connection()
                    else
                      const _SpeedPicker(),
                    const SizedBox(height: 20),
                    const _Hairline(),
                    const SizedBox(height: 14),
                    const _Volume(),
                  ],
                ),
              ),
            ),
            const _Dock(),
          ],
        ),
      ),
    );
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector();

  @override
  Widget build(BuildContext context) {
    final desk = context.read<PracticeDesk>();
    final view = context
        .select<PracticeDesk, ({bool enabled, PracticeMode mode})>(
          (d) => (enabled: d.canSwitch, mode: d.mode),
        );
    Widget label(PracticeMode mode, String title) => Container(
      alignment: Alignment.center,
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        title,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 15,
          color: view.mode == mode ? _Ink.white : _Ink.quiet,
        ),
      ),
    );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: CupertinoSlidingSegmentedControl<PracticeMode>(
        groupValue: view.mode,
        backgroundColor: _Ink.panel,
        thumbColor: _Ink.raised,
        disabledChildren: view.enabled
            ? const {}
            : {
                if (view.mode != PracticeMode.fixed)
                  PracticeMode.fixed
                else
                  PracticeMode.follow,
              },
        children: {
          PracticeMode.follow: label(PracticeMode.follow, '跟随演奏'),
          PracticeMode.fixed: label(PracticeMode.fixed, '固定速度'),
        },
        onValueChanged: (mode) {
          if (mode != null) unawaited(desk.selectMode(mode));
        },
      ),
    );
  }
}

class _FollowStatus extends StatelessWidget {
  const _FollowStatus();

  @override
  Widget build(BuildContext context) {
    final state = context.select<PracticeDesk, ({String label, String detail})>(
      _description,
    );
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            state.label,
            style: const TextStyle(
              fontSize: 26,
              color: _Ink.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(state.detail, style: _caption),
        ],
      ),
    );
  }

  static ({String label, String detail}) _description(PracticeDesk d) {
    if (d.closingInput && !d.hasSession) {
      return (label: '正在断开连接', detail: '等待电子琴释放时，也可以切换到固定速度。');
    }
    if (d.busy) {
      return (label: d.pairingOpen ? '正在配对' : '正在准备', detail: '请保持电子琴连接。');
    }
    if (d.finished) return (label: '乐章完成', detail: '点下方按钮，再从曲首弹一遍。');
    if (!d.hasSession) return (label: '从曲首开始', detail: '由你先弹钢琴，弦乐会跟着你的速度加入。');
    if (!d.inputState.isConnected) {
      return (label: '连接中断', detail: '检查连接，然后重新开始。');
    }
    if (d.player.isPlaying) {
      return d.position < d.range.cue
          ? (label: '已跟上 · 钢琴独奏', detail: '继续弹奏，弦乐会在谱面到达合奏处时加入。')
          : (label: '正在跟随', detail: '伴奏速度会随你的演奏调整。');
    }
    if (d.player.state == PlaybackState.paused) {
      return (label: '等待重新进入', detail: '休止结束后，请接着弹奏。');
    }
    if (d.receivedNote) return (label: '收到琴键输入', detail: '请继续弹奏，正在定位乐句。');
    return (label: '等待起奏', detail: '从第一小节开始弹，定位后弦乐会自动跟随。');
  }
}

class _Connection extends StatelessWidget {
  const _Connection();

  @override
  Widget build(BuildContext context) {
    final desk = context.read<PracticeDesk>();
    final view = context
        .select<
          PracticeDesk,
          ({bool enabled, bool active, String label, bool connected})
        >((d) {
          final state = d.inputState;
          final status = midiConnectionPresentation(
            sessionActive: d.hasSession,
            isConnected: state.isConnected,
            primaryDeviceName: state.devices.length > 1
                ? '${state.devices.length} 个 MIDI 输入'
                : state.primaryDeviceName,
            followState: d.player.state == PlaybackState.paused
                ? FollowModeState.waitingForOnset
                : d.followState,
            waitingForPiano: d.player.state == PlaybackState.stopped,
            locating: d.receivedNote && d.player.state == PlaybackState.stopped,
          );
          return (
            enabled: d.canSwitch && !d.closingInput,
            active: d.hasSession,
            label: status.label,
            connected: status.healthy,
          );
        });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('电子琴', style: _sectionTitle),
        const SizedBox(height: 10),
        if (view.active)
          _StatusDot(view.label, color: view.connected ? _Ink.mint : _Ink.quiet)
        else ...[
          const Text('先用 USB 直连 iPhone，开始时会检测电子琴。', style: _caption),
          CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: view.enabled ? () => unawaited(desk.pair()) : null,
            child: const Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(CupertinoIcons.bluetooth, size: 18, color: _Ink.quiet),
                Text(
                  '配对蓝牙琴',
                  style: TextStyle(fontSize: 15, color: _Ink.quiet),
                ),
                Text('（测试中）', style: _caption),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _RangePicker extends StatelessWidget {
  const _RangePicker();

  Future<void> _choose(BuildContext context, PracticeDesk desk) async {
    final index = await showCupertinoModalPopup<int>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: const Text('选择练习段落'),
        actions: [
          for (final (i, range) in desk.ranges.indexed)
            CupertinoActionSheetAction(
              isDefaultAction: desk.selection == i,
              onPressed: () => Navigator.of(sheet).pop(i),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (desk.selection == i) ...[
                        const Icon(CupertinoIcons.check_mark, size: 18),
                        const SizedBox(width: 8),
                      ],
                      Flexible(child: Text(range.name)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_time(range.start)} – ${_time(range.end)}',
                    style: _caption.merge(_numbers),
                  ),
                ],
              ),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(sheet).pop(),
          child: const Text('取消'),
        ),
      ),
    );
    if (index != null && context.mounted) await desk.chooseRange(index);
  }

  @override
  Widget build(BuildContext context) {
    final desk = context.read<PracticeDesk>();
    final view = context
        .select<
          PracticeDesk,
          ({bool enabled, bool finished, bool playing, PracticeRange range})
        >(
          (d) => (
            enabled: d.canSwitch,
            finished: d.finished,
            playing: d.player.isPlaying,
            range: d.range,
          ),
        );
    return CupertinoButton(
      padding: EdgeInsets.zero,
      alignment: Alignment.centerLeft,
      onPressed: view.enabled ? () => unawaited(_choose(context, desk)) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  view.range.name,
                  style: const TextStyle(
                    fontSize: 26,
                    color: _Ink.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                CupertinoIcons.chevron_down_circle,
                size: 22,
                color: view.enabled ? _Ink.gold : _Ink.faint,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Semantics(
            liveRegion: view.finished,
            child: Text(
              view.finished
                  ? '本段完成 · 可以再来一次'
                  : view.playing
                  ? '定速播放中 · 暂停后可换段'
                  : '点选段落，或拖动下方进度定位',
              style: _caption,
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeedPicker extends StatelessWidget {
  const _SpeedPicker();

  @override
  Widget build(BuildContext context) {
    final desk = context.read<PracticeDesk>();
    final view = context.select<PracticeDesk, ({double speed, bool enabled})>(
      (d) => (speed: d.player.playbackSpeed, enabled: d.canEdit),
    );
    final large = MediaQuery.textScalerOf(context).scale(16) > 20;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('练习速度', style: _sectionTitle),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final count = large || box.maxWidth < 270 ? 2 : 4;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (value, label) in const [
                  (.5, '0.5×'),
                  (.75, '0.75×'),
                  (1.0, '原速'),
                  (1.25, '1.25×'),
                ])
                  SizedBox(
                    width: (box.maxWidth - (count - 1) * 8) / count,
                    child: Semantics(
                      selected: view.speed == value,
                      child: CupertinoButton(
                        minimumSize: const Size(44, 44),
                        color: view.speed == value ? _Ink.tint : _Ink.panel,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 10,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        onPressed: view.enabled
                            ? () => desk.setSpeed(value)
                            : null,
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: view.speed == value ? _Ink.gold : _Ink.white,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Volume extends StatelessWidget {
  const _Volume();

  @override
  Widget build(BuildContext context) {
    final player = context.read<PracticeDesk>().player;
    final view = context.select<PracticeDesk, ({bool enabled, double level})>(
      (d) => (enabled: d.player.stringsEnabled, level: d.player.stringsVolume),
    );
    return Column(
      children: [
        MergeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => player.setStringsEnabled(!view.enabled),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '弦乐伴奏',
                      style: _sectionTitle,
                      semanticsLabel: '弦乐伴奏开关',
                    ),
                  ),
                  CupertinoSwitch(
                    value: view.enabled,
                    activeTrackColor: _Ink.gold,
                    thumbColor: _Ink.white,
                    onChanged: player.setStringsEnabled,
                  ),
                ],
              ),
            ),
          ),
        ),
        Row(
          children: [
            Icon(
              view.enabled && view.level > 0
                  ? CupertinoIcons.speaker_2_fill
                  : CupertinoIcons.speaker_slash_fill,
              size: 19,
              color: _Ink.quiet,
            ),
            Expanded(
              child: Semantics(
                label: '弦乐伴奏音量',
                child: CupertinoSlider(
                  value: view.level,
                  activeColor: _Ink.gold,
                  onChanged: view.enabled ? player.setStringsVolume : null,
                ),
              ),
            ),
            Text(
              view.enabled ? '${(view.level * 100).round()}%' : '静音',
              style: _caption.merge(_numbers),
            ),
          ],
        ),
      ],
    );
  }
}

/// 演奏台与读谱页共用同一组操作；保留随时暂停或结束跟随的入口。
class _Dock extends StatelessWidget {
  const _Dock({this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final desk = context.read<PracticeDesk>();
    final view = context
        .select<
          PracticeDesk,
          ({
            bool auto,
            bool active,
            bool busy,
            bool playing,
            bool muted,
            bool finished,
            String? notice,
            bool atStart,
          })
        >(
          (d) => (
            auto: d.automatic,
            active: d.hasSession,
            busy: d.busy || (d.automatic && d.closingInput && !d.hasSession),
            playing: d.player.isPlaying,
            muted: d.muted,
            finished: d.finished,
            notice: d.notice,
            atStart: d.position <= d.range.start,
          ),
        );
    final action = view.auto
        ? (view.active
              ? '停止跟随'
              : view.notice != null
              ? '重新开始跟随'
              : '开始跟随')
        : view.playing
        ? '暂停'
        : view.finished
        ? '再来一次'
        : view.atStart
        ? '开始练习'
        : '继续练习';
    final icon = view.auto
        ? (view.active ? CupertinoIcons.stop_fill : CupertinoIcons.piano)
        : view.playing
        ? CupertinoIcons.pause_fill
        : view.finished
        ? CupertinoIcons.arrow_counterclockwise
        : CupertinoIcons.play_fill;
    final main = _Action(
      label: action,
      icon: icon,
      loading: view.busy,
      compact: compact,
      onPressed: view.busy ? null : () => unawaited(desk.toggle()),
    );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.45,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          compact ? 4 : 10,
          20,
          compact ? 6 : 14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (view.notice case final message?)
              _Note(message, error: true)
            else if (view.muted)
              const _Note('弦乐已静音'),
            if (view.auto)
              main
            else
              Row(
                children: [
                  _IconButton(
                    label: '停止并回到段首',
                    icon: CupertinoIcons.stop_fill,
                    caption: '停止',
                    onPressed: view.busy || (!view.playing && view.atStart)
                        ? null
                        : () => unawaited(desk.stop()),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: main),
                  const SizedBox(width: 12),
                  _IconButton(
                    label: '从段首重练',
                    icon: CupertinoIcons.arrow_counterclockwise,
                    caption: '重来',
                    color: _Ink.gold,
                    onPressed: view.busy
                        ? null
                        : () => unawaited(desk.restart()),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
