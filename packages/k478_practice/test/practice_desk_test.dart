import 'dart:async';
import 'dart:io';

import 'package:core_midi_input/core_midi_input.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:k478_practice/k478_practice.dart';
import 'package:k478_practice/src/core/k478_player.dart';
import 'package:k478_practice/src/core/midi_engine.dart';
import 'package:k478_practice/src/core/midi_parser.dart';
import 'package:k478_practice/src/practice_desk.dart';

/// 使用候选包实际的 MIDI、播放器、跟随会话与选段。只替换外设、时钟与音频出口。
class _SilentEngine implements MidiPlaybackEngine {
  int attacks = 0;
  bool failLoad = false;
  @override
  bool isReady = true;
  @override
  Future<void> loadSoundfontsFromAssets(Map<int, String> assets) async {
    if (failLoad) throw StateError('load failed');
    isReady = true;
  }

  @override
  Future<void> noteOn({
    required int channel,
    required int note,
    required int velocity,
  }) async {
    attacks++;
  }

  @override
  Future<void> noteOff({required int channel, required int note}) async {}
  @override
  Future<void> allNotesOff() async {}
  @override
  Future<void> setInstrument({
    required int channel,
    required int program,
    int bank = 0,
  }) async {}
  @override
  Future<void> controlChange({
    required int channel,
    required int controller,
    required int value,
  }) async {}
  @override
  Future<void> dispose() async {}
}

class _Keyboard implements MidiInput {
  final notes = StreamController<MidiInputMessage>.broadcast();
  final devices = StreamController<MidiInputState>.broadcast();
  Completer<void>? startGate;
  bool started = false;
  bool closed = false;
  @override
  MidiInputState state = const MidiInputState(
    devices: [MidiInputDevice(id: 'usb', name: 'Digital Piano')],
  );
  @override
  Stream<MidiInputState> get states => devices.stream;
  @override
  Stream<MidiInputMessage> get messages => notes.stream;
  @override
  Future<void> start() async {
    started = true;
    await startGate?.future;
  }

  void press(int pitch) => notes.add(
    MidiInputMessage(
      status: 0x90,
      data1: pitch,
      data2: 80,
      timestamp: DateTime(2026),
    ),
  );
  void disconnect() {
    state = const MidiInputState();
    devices.add(state);
  }

  @override
  Future<void> dispose() async {
    await startGate?.future;
    closed = true;
    await Future.wait([notes.close(), devices.close()]);
  }
}

class _Rig {
  final engine = _SilentEngine();
  final inputs = <_Keyboard>[];
  Duration elapsed = Duration.zero;
  double performanceTime = 0;
  late final player = K478PlayerController(
    engine: engine,
    elapsedProvider: () => elapsed,
  );
  late final desk = PracticeDesk(
    player: player,
    inputFactory: () => inputs.removeAt(0),
    followTime: () => performanceTime,
  );

  Future<void> load() async {
    await player.loadSong(
      MidiFileParser().parseBytes(
        File('assets/midi/mozart_k478_piano_quartet.mid').readAsBytesSync(),
        fileName: 'mozart_k478_piano_quartet.mid',
      ),
    );
    await player.prepareSoundfont();
  }

  Future<void> mount(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double scale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      K478PracticeApp(
        deskFactory: () => desk,
        textScalerOverride: TextScaler.linear(scale),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> advance(WidgetTester tester, int ms) async {
    elapsed += Duration(milliseconds: ms);
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump();
  }

  Future<void> lock(WidgetTester tester, _Keyboard keyboard) async {
    final opening = [for (final track in player.performerTracks) ...track.notes]
      ..sort((a, b) => a.startTick.compareTo(b.startTick));
    for (final note in opening.take(24)) {
      performanceTime = note.startTime;
      keyboard.press(note.noteNumber);
      await tester.pump();
      if (player.isPlaying) break;
    }
    expect(player.isPlaying, isTrue);
  }
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

// StreamSubscription.cancel 的已完成 Future 可能在测试的假时钟之外排队。
Future<void> _flushInput(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump();
    await tester.runAsync(() => Future<void>.value());
  }
  await tester.pump();
}

void main() {
  testWidgets('正在接琴时不能播放、定位、换模式或重复启动', (tester) async {
    final rig = _Rig();
    await rig.load();
    final keyboard = _Keyboard()..startGate = Completer<void>();
    rig.inputs.add(keyboard);
    await rig.mount(tester);
    await _tap(tester, find.text('进入 MIDI 排练'));
    await tester.tap(find.text('开始跟随'));
    await tester.pump();
    await tester.pump();
    expect(keyboard.started, isTrue);
    expect(rig.desk.busy, isTrue);
    final spinner = find.byType(CupertinoActivityIndicator);
    final button = find.ancestor(
      of: spinner,
      matching: find.byType(CupertinoButton),
    );
    expect(tester.widget<CupertinoButton>(button).onPressed, isNull);
    expect(find.bySemanticsLabel('播放位置'), findsNothing);
    expect(find.text('重来'), findsNothing);
    expect(find.text('停止'), findsNothing);
    await tester.tap(find.text('固定速度'));
    await tester.pump();
    expect(rig.desk.automatic, isTrue);
    expect(rig.player.isPlaying, isFalse);
    keyboard.startGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('等待起奏'), findsOneWidget);
    await tester.tap(find.text('停止跟随'));
    await _flushInput(tester);
    expect(keyboard.closed, isTrue);
    expect(rig.desk.hasSession, isFalse);
  });

  testWidgets('段尾完成状态可以播报，进度调整和重来的读屏动作可用', (tester) async {
    final rig = _Rig();
    await rig.load();
    await rig.mount(tester);
    await _tap(tester, find.text('固定速度'));
    await _tap(tester, find.text('进入定速排练'));
    await rig.desk.seek(.5);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.bySemanticsLabel('播放位置')),
      isSemantics(
        isSlider: true,
        hasIncreaseAction: true,
        hasDecreaseAction: true,
      ),
    );
    expect(find.bySemanticsLabel('弦乐伴奏开关'), findsOneWidget);
    expect(find.bySemanticsLabel('弦乐伴奏音量'), findsOneWidget);
    await rig.desk.seek(.999);
    await rig.desk.toggle();
    await rig.advance(tester, 100);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.textContaining('本段完成')),
      isSemantics(isLiveRegion: true),
    );
    expect(
      tester.getSemantics(find.text('再来一次')),
      isSemantics(hasTapAction: true),
    );
    await _tap(tester, find.text('再来一次'));
    expect(rig.player.isPlaying, isTrue);
    await rig.desk.stop();
  });

  testWidgets('横屏分谱可纵向阅读，未放大时横滑翻页', (tester) async {
    final rig = _Rig();
    await rig.load();
    await rig.mount(tester, size: const Size(667, 320));
    await _tap(tester, find.text('钢琴分谱'));
    final page = find.byType(InteractiveViewer);
    final pan = await tester.startGesture(tester.getCenter(page));
    for (var i = 0; i < 6; i++) {
      await pan.moveBy(const Offset(0, -18));
      await tester.pump(const Duration(milliseconds: 32));
    }
    await pan.up();
    await tester.pumpAndSettle();
    expect(rig.desk.scoreView?.y, lessThan(0));
    final turn = await tester.startGesture(tester.getCenter(page));
    for (var i = 0; i < 10; i++) {
      await turn.moveBy(const Offset(-42, 0));
      await tester.pump(const Duration(milliseconds: 32));
    }
    await turn.up();
    await tester.pumpAndSettle();
    expect(find.text('Rondo 钢琴声部 · 2/9'), findsOneWidget);
  });

  testWidgets('双指缩放可放大谱面，放大后拖动不误翻页', (tester) async {
    final rig = _Rig();
    await rig.load();
    await rig.mount(tester);
    await _tap(tester, find.text('钢琴分谱'));
    final page = find.byType(InteractiveViewer);
    final center = tester.getCenter(page);
    final a = await tester.startGesture(
      center - const Offset(0, 42),
      pointer: 1,
    );
    final b = await tester.startGesture(
      center + const Offset(0, 42),
      pointer: 2,
    );
    for (var i = 0; i < 5; i++) {
      await a.moveBy(const Offset(0, -12));
      await b.moveBy(const Offset(0, 12));
      await tester.pump(const Duration(milliseconds: 32));
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(rig.desk.scoreView?.scale, greaterThan(1.2));
    expect(find.byIcon(CupertinoIcons.zoom_out), findsOneWidget);
    await tester.drag(page, const Offset(-280, 0));
    await tester.pumpAndSettle();
    expect(rig.desk.scorePage, 0);
    await _tap(tester, find.byIcon(CupertinoIcons.zoom_out));
    expect(rig.desk.scoreView?.scale, 1);
  });

  testWidgets('音色加载失败可先翻谱，重试后恢复定速入口', (tester) async {
    final rig = _Rig();
    await rig.load();
    rig.engine
      ..isReady = false
      ..failLoad = true;
    await rig.mount(tester);
    expect(find.text('重新载入'), findsOneWidget);
    await _tap(tester, find.text('钢琴分谱'));
    expect(find.text('Rondo 钢琴声部 · 1/9'), findsOneWidget);
    await _tap(tester, find.byIcon(CupertinoIcons.chevron_back));
    rig.engine.failLoad = false;
    await _tap(tester, find.text('固定速度'));
    await _tap(tester, find.text('重新载入'));
    expect(find.text('进入定速排练'), findsOneWidget);
    expect(rig.player.currentTime, closeTo(76, .001));
  });

  testWidgets('手动进度条按选段定位，静音与拖动不改变选定的速度', (tester) async {
    final rig = _Rig();
    await rig.load();
    await rig.mount(tester);
    await _tap(tester, find.text('固定速度'));
    await _tap(tester, find.text('进入定速排练'));
    await _tap(tester, find.text('0.5×'));
    expect(find.textContaining('3.3 秒后弹钢琴'), findsOneWidget);
    final bar = find.bySemanticsLabel('播放位置');
    expect(bar, findsOneWidget);
    final rect = tester.getRect(bar);
    await tester.tapAt(rect.center);
    await tester.pumpAndSettle();
    expect(rig.desk.position, closeTo(84, .01));
    await tester.dragFrom(rect.center, Offset(rect.width * .36, 0));
    await tester.pumpAndSettle();
    expect(rig.desk.position, greaterThan(88));
    await _tap(tester, find.byType(CupertinoSwitch));
    expect(rig.desk.muted, isTrue);
    expect(find.text('弦乐已静音'), findsOneWidget);
    await _tap(tester, find.byType(CupertinoSwitch));
    expect(rig.player.stringsEnabled, isTrue);
    expect(rig.player.playbackSpeed, .5);
  });

  testWidgets('首页、演奏台和读谱页的可点控件符合 iOS 尺寸并有语义标签', (tester) async {
    final rig = _Rig();
    await rig.load();
    await rig.mount(tester);
    Future<void> check() async {
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }

    await check();
    await _tap(tester, find.text('进入 MIDI 排练'));
    await check();
    await _tap(tester, find.text('固定速度'));
    await check();
    await _tap(tester, find.byIcon(CupertinoIcons.book));
    await check();
  });

  testWidgets('定速默认从弦乐起拍，两个短段在空档停下，重练保留速度和音量', (tester) async {
    final rig = _Rig();
    await rig.load();
    final desk = rig.desk;
    addTearDown(desk.dispose);
    expect(desk.range.duration, closeTo(480, .5));
    await desk.selectMode(PracticeMode.fixed);
    expect(desk.range.name, '先听弦乐，再接钢琴');
    expect(desk.position, closeTo(76, .001));
    expect(desk.range.cue - desk.position, closeTo(1.667, .001));
    final strings = rig.player.song!.tracks
        .where((t) => k478AccompanimentTrackIndexes.contains(t.index))
        .expand((t) => t.notes);
    for (final range in desk.ranges.skip(1)) {
      expect(
        strings.where((n) => n.startTime <= range.end && n.endTime > range.end),
        isEmpty,
      );
    }
    desk.setSpeed(.75);
    rig.player.setStringsVolume(.57);
    await desk.toggle();
    await rig.advance(tester, 50);
    expect(rig.engine.attacks, greaterThan(0), reason: '段首同 tick 的弦乐不能漏掉');
    await desk.restart();
    expect(desk.position, desk.range.start);
    expect(desk.finished, isFalse);
    await desk.seek(.997);
    await rig.advance(tester, 150);
    expect(rig.player.state, PlaybackState.paused);
    expect(desk.finished, isTrue);
    expect(desk.position, desk.range.end);
    await desk.toggle();
    expect(desk.position, desk.range.start);
    expect(rig.player.playbackSpeed, .75);
    expect(rig.player.stringsVolume, .57);
    await desk.stop();
    await desk.chooseRange(1);
    expect(desk.range.cue, closeTo(10.667, .001));
    await desk.toggle();
    await desk.seek(.998);
    await rig.advance(tester, 180);
    expect(desk.finished, isTrue);
    await desk.chooseRange(0);
    await desk.seek(.9999);
    await desk.toggle();
    await rig.advance(tester, 200);
    expect(desk.finished, isTrue);
    expect(desk.position, rig.player.totalDuration);
    await desk.stop();
  });

  testWidgets('跟随等待琴键和定位，锁定后才显示已跟上，断线可重试，曲终释放输入', (tester) async {
    final rig = _Rig();
    await rig.load();
    final first = _Keyboard(), second = _Keyboard();
    rig.inputs.addAll([first, second]);
    await rig.mount(tester);
    await _tap(tester, find.text('进入 MIDI 排练'));
    await _tap(tester, find.text('开始跟随'));
    expect(find.text('等待起奏'), findsOneWidget);
    expect(find.text('Digital Piano · 跟随中'), findsNothing);
    expect(rig.player.isPlaying, isFalse);
    first.press(0);
    await tester.pumpAndSettle();
    expect(rig.desk.receivedNote, isTrue);
    expect(find.text('收到琴键输入'), findsOneWidget);
    await rig.lock(tester, first);
    await tester.pump();
    expect(find.text('已跟上 · 钢琴独奏'), findsOneWidget);
    expect(rig.engine.attacks, 0);
    await rig.desk.selectMode(PracticeMode.fixed);
    await rig.desk.seek(.5);
    expect(rig.desk.automatic, isTrue);
    expect(rig.desk.position, lessThan(rig.desk.range.cue));
    first.disconnect();
    await _flushInput(tester);
    expect(first.closed, isTrue);
    expect(rig.player.isPlaying, isFalse);
    expect(rig.desk.hasSession, isFalse);
    expect(find.textContaining('MIDI 连接已中断'), findsOneWidget);
    await _tap(tester, find.text('重新开始跟随'));
    expect(find.text('等待起奏'), findsOneWidget);
    await rig.lock(tester, second);
    await rig.player.seekTo(rig.player.totalDuration - .05);
    await rig.advance(tester, 200);
    await _flushInput(tester);
    expect(second.closed, isTrue);
    expect(rig.desk.hasSession, isFalse);
    expect(find.text('乐章完成'), findsOneWidget);
    expect(rig.desk.canSwitch, isTrue);
  });

  testWidgets('启动卡住时退页立即归还播放器，迟到的设备不会关掉新的定速练习', (tester) async {
    final rig = _Rig();
    await rig.load();
    final desk = rig.desk;
    addTearDown(desk.dispose);
    final keyboard = _Keyboard()..startGate = Completer<void>();
    rig.inputs.add(keyboard);
    final opening = desk.toggle();
    await tester.pump();
    expect(keyboard.started, isTrue);
    final leaving = desk.suspend(background: true);
    await tester.pump();
    expect(desk.hasSession, isFalse);
    expect(desk.busy, isFalse);
    expect(desk.closingInput, isTrue);
    await Future.wait([opening, leaving]);
    await desk.toggle();
    expect(desk.hasSession, isFalse);
    await desk.selectMode(PracticeMode.fixed);
    await desk.toggle();
    keyboard.startGate!.complete();
    await tester.pump();
    expect(keyboard.closed, isTrue);
    expect(desk.closingInput, isFalse);
    expect(rig.player.isPlaying, isTrue);
    await desk.stop();
  });

  testWidgets('没有可用设备时给出连接办法，启动超时可改用定速', (tester) async {
    final rig = _Rig();
    await rig.load();
    final desk = rig.desk;
    addTearDown(desk.dispose);
    final missing = _Keyboard()..state = const MidiInputState();
    final delayed = _Keyboard()..startGate = Completer<void>();
    rig.inputs.addAll([missing, delayed]);
    await desk.toggle();
    await tester.pump();
    expect(desk.hasSession, isFalse);
    expect(desk.notice, contains('USB'));
    final opening = desk.toggle();
    await tester.pump();
    await tester.pump(const Duration(seconds: 11));
    expect(desk.busy, isFalse);
    expect(desk.notice, contains('超时'));
    await opening;
    await desk.selectMode(PracticeMode.fixed);
    expect(desk.canEdit, isTrue);
    delayed.startGate!.complete();
    await tester.pump();
    expect(delayed.closed, isTrue);
  });

  testWidgets('定速选段、调速、读谱重来和离开演奏台共用同一个播放器', (tester) async {
    final rig = _Rig();
    await rig.load();
    await rig.mount(tester);
    await _tap(tester, find.text('固定速度'));
    await _tap(tester, find.text('进入定速排练'));
    await _tap(tester, find.text('先听弦乐，再接钢琴'));
    await _tap(tester, find.text('开场合奏'));
    await _tap(tester, find.text('0.75×'));
    await _tap(tester, find.text('开始练习'));
    expect(rig.player.isPlaying, isTrue);
    await rig.advance(tester, 160);
    await _tap(tester, find.byIcon(CupertinoIcons.book));
    expect(rig.player.isPlaying, isTrue);
    expect(find.text('Rondo 钢琴声部 · 1/9'), findsOneWidget);
    // 播放器在 restart 时会重置内部 Stopwatch，测试时钟也从 0 重新起算。
    rig.elapsed = Duration.zero;
    await _tap(tester, find.byIcon(CupertinoIcons.arrow_counterclockwise));
    expect(rig.desk.position, rig.desk.range.start);
    expect(rig.player.isPlaying, isTrue);
    await _tap(tester, find.text('暂停'));
    expect(rig.player.isPlaying, isFalse);
    await _tap(tester, find.byIcon(CupertinoIcons.chevron_back));
    expect(find.text('开场合奏'), findsOneWidget);
    expect(rig.player.playbackSpeed, .75);
    await _tap(tester, find.text('开始练习'));
    await _tap(tester, find.byIcon(CupertinoIcons.chevron_back));
    expect(rig.player.isPlaying, isFalse);
    expect(find.text('进入定速排练'), findsOneWidget);
  });

  testWidgets('失去前台焦点立即暂停，恢复后不自行演奏或接琴', (tester) async {
    final rig = _Rig();
    await rig.load();
    final keyboard = _Keyboard();
    rig.inputs.add(keyboard);
    await rig.mount(tester);
    await _tap(tester, find.text('进入 MIDI 排练'));
    await _tap(tester, find.text('开始跟随'));
    await rig.lock(tester, keyboard);
    Future<void> state(AppLifecycleState state) async {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
    }

    await state(AppLifecycleState.inactive);
    expect(rig.desk.hasSession, isFalse);
    expect(rig.player.isPlaying, isFalse);
    await state(AppLifecycleState.hidden);
    await state(AppLifecycleState.paused);
    await state(AppLifecycleState.resumed);
    await _flushInput(tester);
    expect(rig.desk.hasSession, isFalse);
    expect(keyboard.closed, isTrue);
    await _tap(tester, find.text('固定速度'));
    await _tap(tester, find.text('开始练习'));
    await rig.advance(tester, 140);
    final before = rig.desk.position;
    await state(AppLifecycleState.inactive);
    await state(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(rig.player.isPlaying, isFalse);
    expect(rig.desk.position, before);
    expect(find.text('继续练习'), findsOneWidget);
  });

  for (final (width, height, scale) in [
    (320.0, 568.0, 1.0),
    (320.0, 568.0, 3.0),
    (390.0, 844.0, 2.0),
    (667.0, 320.0, 2.0),
  ]) {
    testWidgets('小屏与辅助字号 $width × $height @ $scale 可从首页进入、定速练习、翻谱、暂停', (
      tester,
    ) async {
      final rig = _Rig();
      await rig.load();
      await rig.mount(tester, size: Size(width, height), scale: scale);
      await _tap(tester, find.text('固定速度'));
      await _tap(tester, find.text('进入定速排练'));
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('开始练习'));
      expect(rig.player.isPlaying, isTrue);
      await _tap(tester, find.byIcon(CupertinoIcons.book));
      await _tap(tester, find.byIcon(CupertinoIcons.chevron_right));
      expect(find.text('Rondo 钢琴声部 · 2/9'), findsOneWidget);
      await _tap(tester, find.text('暂停'));
      expect(rig.player.isPlaying, isFalse);
      await _tap(tester, find.byIcon(CupertinoIcons.chevron_back));
      await _tap(tester, find.text('跟随演奏'));
      expect(rig.desk.automatic, isTrue);
      expect(tester.takeException(), isNull);
    });
  }
}
