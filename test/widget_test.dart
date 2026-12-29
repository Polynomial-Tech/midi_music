import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:midi_music/app.dart';
import 'package:midi_music/core/midi/midi_player.dart';
import 'package:midi_music/core/settings/app_settings.dart';
import 'package:midi_music/models/midi_track.dart';
import 'package:midi_music/ui/widgets/performance_console.dart';
import 'package:midi_music/ui/widgets/track_salon.dart';

void main() {
  testWidgets('首页只暴露 K.478 的 USB MIDI 试用入口', (WidgetTester tester) async {
    await _pumpApp(tester);

    expect(find.text('K.478 排练'), findsWidgets);
    expect(find.text('钢琴四重奏\nK.478'), findsOneWidget);
    expect(find.byKey(const Key('start-k478-usb-practice')), findsOneWidget);
    expect(find.byKey(const Key('view-k478-pdf-score')), findsOneWidget);
    expect(find.text('导入乐谱文件'), findsNothing);
    expect(find.text('月光奏鸣曲 第一乐章'), findsNothing);
    expect(find.textContaining('MusicXML'), findsOneWidget);
  });

  testWidgets('开始按钮载入内置 K.478 并进入演奏台', (WidgetTester tester) async {
    await _pumpApp(tester);

    await tester.tap(find.byKey(const Key('start-k478-usb-practice')));
    await tester.pumpAndSettle();

    expect(find.text('mozart k478 piano quartet'), findsWidgets);
    expect(find.byKey(const Key('midi-piano-roll')), findsOneWidget);
    expect(find.byKey(const Key('k478-measure-rail')), findsOneWidget);
    expect(find.text('第 1 小节'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('k478-measure-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('k478-measure-2')));
    await tester.pumpAndSettle();

    expect(find.text('第 2 小节'), findsOneWidget);
  });

  testWidgets('同一播放器切歌后，旧小节按钮不能跳转新曲目，切回时重新定位', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.byKey(const Key('start-k478-usb-practice')));
    await tester.pumpAndSettle();

    final rail = find.byKey(const Key('k478-measure-rail'));
    final player = tester.element(rail).read<MidiPlayerController>();
    final original = player.songData!;
    final previousTap = tester
        .widget<CupertinoButton>(find.byKey(const Key('k478-measure-2')))
        .onPressed!;
    player.loadSong(
      MidiSongData(
        fileName: 'empty.mid',
        format: 1,
        ticksPerBeat: 480,
        tracks: const [],
        timeline: const [],
        tempoChanges: const [],
        timeSignatureChanges: const [],
        totalTicks: 9600,
        totalDuration: 10,
      ),
    );
    previousTap();
    expect(player.currentTime, 0);
    await tester.pumpAndSettle();
    expect(rail, findsNothing);

    player.loadSong(original);
    await tester.pumpAndSettle();
    expect(rail, findsOneWidget);
    expect(find.text('第 1 小节'), findsOneWidget);
  });

  testWidgets('跟随启动后立即点小节不跳转，停止跟随后可以跳转', (tester) async {
    final player = await _prepareFollow(tester);
    final console = find.byType(PerformanceConsole);
    final measure = find.byKey(const Key('k478-measure-2'));
    final tap = tester.widget<CupertinoButton>(measure).onPressed!;
    final starting = tester
        .widget<PerformanceConsole>(console)
        .onToggleFollow();
    tap();
    expect(player.currentTime, 0);
    await starting;
    await tester.pump();
    expect(tester.widget<PerformanceConsole>(console).isFollowMode, isTrue);
    expect(tester.widget<CupertinoButton>(measure).onPressed, isNull);
    await tester.widget<PerformanceConsole>(console).onToggleFollow();
    await tester.pumpAndSettle();
    tester.widget<CupertinoButton>(measure).onPressed!();
    expect(player.currentTime, greaterThan(1));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('跟随启动时立即切后台会取消启动，回到前台需手动开启', (tester) async {
    final player = await _prepareFollow(tester);
    final console = find.byType(PerformanceConsole);
    final starting = tester
        .widget<PerformanceConsole>(console)
        .onToggleFollow();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await starting;
    await tester.pumpAndSettle();
    expect(tester.widget<PerformanceConsole>(console).isFollowMode, isFalse);
    expect(player.songData!.tracks[4].isMuted, isFalse);
    final measure = find.byKey(const Key('k478-measure-2'));
    expect(tester.widget<CupertinoButton>(measure).onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('跟随中切歌会释放旧声部，保留新曲静音设置并清空选择', (tester) async {
    final player = await _prepareFollow(tester);
    final console = find.byType(PerformanceConsole);
    final old = player.songData!;
    final previousTrack = old.tracks[4];
    await tester.widget<PerformanceConsole>(console).onToggleFollow();
    expect(previousTrack.isMuted, isTrue);
    final replacement = MidiTrackInfo(index: 4, notes: previousTrack.notes)
      ..isMuted = true;
    player.loadSong(
      MidiSongData(
        fileName: 'replacement.mid',
        format: old.format,
        ticksPerBeat: old.ticksPerBeat,
        tracks: [replacement],
        timeline: const [],
        tempoChanges: old.tempoChanges,
        timeSignatureChanges: old.timeSignatureChanges,
        totalTicks: old.totalTicks,
        totalDuration: old.totalDuration,
      ),
    );
    await tester.pumpAndSettle();
    final current = tester.widget<PerformanceConsole>(console);
    expect(current.isFollowMode, isFalse);
    expect(current.performerTrackIndices, isEmpty);
    expect(previousTrack.isMuted, isFalse);
    expect(replacement.isMuted, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('分析器拒绝超限曲目时只隐藏小节导航', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.byKey(const Key('start-k478-usb-practice')));
    await tester.pumpAndSettle();
    final rail = find.byKey(const Key('k478-measure-rail'));
    final player = tester.element(rail).read<MidiPlayerController>();
    final song = player.songData!;
    player.loadSong(
      MidiSongData(
        fileName: 'over-limit.mid',
        format: song.format,
        ticksPerBeat: song.ticksPerBeat,
        tracks: [
          ...song.tracks,
          for (var i = 6; i < 66; i++)
            MidiTrackInfo(index: i, notes: [song.tracks[1].notes.first]),
        ],
        timeline: song.timeline,
        tempoChanges: song.tempoChanges,
        timeSignatureChanges: song.timeSignatureChanges,
        totalTicks: song.totalTicks,
        totalDuration: song.totalDuration,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(rail, findsNothing);
    expect(find.byType(PerformanceConsole), findsOneWidget);
  });

  testWidgets('分谱入口打开 K.478 离线页面阅读器', (WidgetTester tester) async {
    await _pumpApp(tester);

    await tester.tap(find.byKey(const Key('view-k478-pdf-score')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('pdf-score-viewer')), findsOneWidget);
    expect(find.text('K.478 钢琴分谱'), findsOneWidget);
    expect(find.text('1 / 21'), findsOneWidget);
  });

  testWidgets('设置页说明不采集麦克风', (WidgetTester tester) async {
    await _pumpApp(tester);

    await tester.tap(find.byIcon(CupertinoIcons.gear_alt_fill));
    await tester.pumpAndSettle();

    expect(find.text('排练偏好'), findsOneWidget);
    expect(find.text('电子琴输入'), findsOneWidget);
    expect(find.textContaining('不采集麦克风音频'), findsOneWidget);
  });
}

class _ReadyPlayer extends MidiPlayerController {
  @override
  bool get isSoundfontReady => true;
}

Future<_ReadyPlayer> _prepareFollow(WidgetTester tester) async {
  const methods = MethodChannel('com.midimusic.midi_music/midi_input/methods');
  const events = MethodChannel('com.midimusic.midi_music/midi_input/events');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(events, (_) async => null);
  messenger.setMockMethodCallHandler(methods, (call) async {
    if (call.method == 'start') {
      return [
        {'id': 'test', 'name': 'Test Keyboard'},
      ];
    }
    return null;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockMethodCallHandler(events, null);
  });
  final player = _ReadyPlayer();
  await _pumpApp(tester, player: player);
  await tester.tap(find.byKey(const Key('start-k478-usb-practice')));
  await tester.pumpAndSettle();
  final console = tester.widget<PerformanceConsole>(
    find.byType(PerformanceConsole),
  );
  expect(console.midiInputState.isConnected, isTrue);
  tester.widget<TrackSalon>(find.byType(TrackSalon)).onSetMelody(4);
  await tester.pump();
  return player;
}

Future<void> _pumpApp(WidgetTester tester, {MidiPlayerController? player}) {
  return tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) =>
              AppSettingsController(storage: _MemorySettingsStorage()),
        ),
        ChangeNotifierProvider(create: (_) => player ?? MidiPlayerController()),
      ],
      child: const MidiMusicApp(),
    ),
  );
}

class _MemorySettingsStorage implements AppSettingsStorage {
  Map<String, Object?> values = {};

  @override
  Future<Map<String, Object?>> read() async =>
      Map<String, Object?>.from(values);

  @override
  Future<void> write(Map<String, Object?> values) async {
    this.values = Map<String, Object?>.from(values);
  }
}
