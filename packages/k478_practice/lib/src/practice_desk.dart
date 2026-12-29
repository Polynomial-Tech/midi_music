import 'dart:async';

import 'package:core_midi_input/core_midi_input.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'core/follow_mode_controller.dart';
import 'core/k478_adaptive_follow_session.dart';
import 'core/k478_player.dart';
import 'core/midi_parser.dart';
import 'core/tempo_map.dart';
import 'models/midi_track.dart';

enum PracticeMode { follow, fixed }

/// 启动会话尚未完成时，也必须锁住手动 transport，避免抢先播放伴奏。
bool isFollowTransportLocked({
  required bool isStartingFollow,
  required bool sessionActive,
}) => isStartingFollow || sessionActive;

/// 仅对随包的 Rondo 定义两个定速练习点。起点、提示与段尾均以 MIDI tick 为准。
/// 不把 MIDI 小节号猜成印刷谱页码。
class PracticeRange {
  const PracticeRange(
    this.name,
    this.start,
    this.end,
    this.cue, {
    this.pianoEnters = false,
  });

  final String name;
  final double start;
  final double end;
  final double cue;
  final bool pianoEnters;
  double get duration => end - start;

  static List<PracticeRange> fromSong(MidiSongData song) {
    final tempo = TempoMap(
      ticksPerBeat: song.ticksPerBeat,
      tempoChanges: song.tempoChanges,
    );
    final seconds = tempo.tickToSeconds;
    return [
      PracticeRange('完整乐章', 0, song.totalDuration, seconds(12288)),
      // 两个段尾都在弦乐空档内。pauseAt 会处理边界上的事件。
      PracticeRange('开场合奏', 0, seconds(24576), seconds(12288)),
      PracticeRange(
        '先听弦乐，再接钢琴',
        seconds(87552),
        seconds(105984),
        seconds(89472),
        pianoEnters: true,
      ),
    ];
  }
}

/// 页面层共用一份演奏状态。跟随器拥有自动模式的播放控制权，
/// 分段、拖动与手动变速只使用定速模式，切换页面不会创建第二个播放器。
class PracticeDesk extends ChangeNotifier {
  PracticeDesk({
    required this.player,
    MidiInput Function()? inputFactory,
    BluetoothMidiPairing pairing = const CoreMidiBluetoothPairing(),
    double Function()? followTime,
  }) : _inputFactory = inputFactory ?? IosMidiInput.new,
       _pairing = pairing,
       _followTime = followTime {
    player.addListener(_playerChanged);
    if (player.song != null) _loadRanges();
  }

  final K478PlayerController player;
  final MidiInput Function() _inputFactory;
  final BluetoothMidiPairing _pairing;
  final double Function()? _followTime;

  static const _asset =
      'packages/k478_practice/assets/midi/mozart_k478_piano_quartet.mid';

  PracticeMode _mode = PracticeMode.follow;
  List<PracticeRange> _ranges = const [];
  // 无需接琴就能听见伴奏的片段，避免用户第一遍等待约 11 秒。
  int _selection = 2;
  int scorePage = 0;
  // 人工阅读的倍率和偏移只在本次排练中保留，不代表自动跟谱。
  ({double width, double height, double scale, double x, double y})? scoreView;
  bool _loading = false;
  String? _loadError;
  String? _notice;
  bool _finished = false;
  bool _pairingOpen = false;
  bool _busy = false;
  bool _disposed = false;
  bool _receivedNote = false;
  PlaybackState _previous = PlaybackState.stopped;

  K478AdaptiveFollowSession? _session;
  _DeskInput? _input;
  bool _closingInput = false;
  Future<void> _tail = Future<void>.value();
  int _generation = 0;

  PracticeMode get mode => _mode;
  bool get automatic => mode == PracticeMode.follow;
  bool get ready =>
      !_loading &&
      player.isSoundfontReady &&
      _ranges.isNotEmpty &&
      _loadError == null;
  String? get loadError => _loadError;
  String? get notice => _notice;
  bool get finished => _finished;
  bool get pairingOpen => _pairingOpen;
  bool get busy => _busy || _pairingOpen;
  bool get hasSession => _session != null;
  bool get closingInput => _closingInput;
  bool get receivedNote => _receivedNote;
  FollowModeState get followState => _session?.state ?? FollowModeState.idle;
  MidiInputState get inputState =>
      _session?.inputState ?? const MidiInputState();
  bool get _followLocked => isFollowTransportLocked(
    isStartingFollow: automatic && _busy,
    sessionActive: hasSession,
  );
  bool get canSwitch =>
      !player.isPlaying &&
      !_pairingOpen &&
      (automatic ? !_followLocked : !_busy);
  bool get canEdit => ready && !automatic && !busy && !hasSession;
  int get selection => automatic ? 0 : _selection;
  List<PracticeRange> get ranges => _ranges;
  PracticeRange get range => _ranges[selection];
  bool get muted => !player.stringsEnabled || player.stringsVolume == 0;
  double get position => _finished
      ? range.end
      : player.currentTime.clamp(range.start, range.end).toDouble();

  void _refresh() {
    if (!_disposed) notifyListeners();
  }

  void _loadRanges() {
    _ranges = List.unmodifiable(PracticeRange.fromSong(player.song!));
  }

  Future<void> prepare() async {
    if (_disposed || _loading || ready) return;
    _loading = true;
    _loadError = null;
    _refresh();
    try {
      if (player.song == null) {
        final data = await rootBundle.load(_asset);
        if (_disposed) return;
        final song = MidiFileParser().parseBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          fileName: 'mozart_k478_piano_quartet.mid',
        );
        await player.loadSong(song);
      }
      if (_disposed) return;
      _loadRanges();
      await player.prepareSoundfont();
      if (_disposed) return;
      if (!automatic) await _toStart();
      if (!player.isSoundfontReady ||
          player.soundfontState == SoundfontState.failed) {
        _loadError = '弦乐音色未能载入。可以重试，或先看钢琴分谱。';
      }
    } catch (_) {
      _loadError = '曲目未能载入。请重试，或先看钢琴分谱。';
    } finally {
      _loading = false;
      _refresh();
    }
  }

  void _playerChanged() {
    final ended =
        _previous == PlaybackState.playing &&
        player.state == PlaybackState.stopped;
    _previous = player.state;
    // 停止/断线已由相应操作负责。活跃会话自然走到曲末时
    // 播放器会归零，此处释放输入，让下一遍可以重新启动。
    if (ended && !_busy && _session?.isActive == true) {
      unawaited(
        _run((token) async {
          await _dropSession();
          if (_current(token)) _finished = true;
        }),
      );
      return;
    }
    _refresh();
  }

  bool _current(int token) => !_disposed && _generation == token;

  /// 用户命令不排长队。退出和后台可以使正在等待的播放指令失效，
  /// 清理完成前不允许重入。pauseAt 的完成另行监听，不能阻塞重练。
  Future<void> _run(
    Future<void> Function(int token) body, {
    bool interrupt = false,
  }) {
    if (_disposed || (_busy && !interrupt)) return Future<void>.value();
    final token = ++_generation;
    _busy = true;
    _notice = null;
    _tail = _tail.then((_) async {
      if (!_current(token)) return;
      try {
        await body(token);
      } catch (_) {
        if (_current(token)) {
          _notice = '排练已中断，请检查设备后重试。';
          await _dropSession();
          await player.pause();
        }
      } finally {
        if (_current(token)) {
          _busy = false;
          _refresh();
        }
      }
    });
    _refresh();
    return _tail;
  }

  Future<void> selectMode(PracticeMode value) async {
    if (!canSwitch || value == _mode) return;
    _mode = value;
    _notice = null;
    _finished = false;
    if (!ready) {
      _refresh();
      return;
    }
    await _run((_) => _toStart());
  }

  Future<void> chooseRange(int index) async {
    if (!canEdit || player.isPlaying || index < 0 || index >= _ranges.length) {
      return;
    }
    _selection = index;
    _finished = false;
    await _run((_) => _toStart());
  }

  Future<void> _toStart() =>
      player.seekTo(range.start, includeEventsAtTarget: true);

  Future<void> _listenForEnd(int token) async {
    final end = range.end;
    await player.pauseAt(end, isCancelled: () => !_current(token));
    if (!_current(token) ||
        player.state != PlaybackState.paused ||
        (player.currentTime - end).abs() > 0.0001) {
      return;
    }
    _finished = true;
    _refresh();
  }

  Future<void> _playFixed(int token, {bool rewind = false}) async {
    final reset =
        rewind ||
        _finished ||
        player.currentTime < range.start ||
        player.currentTime >= range.end;
    if (reset) {
      if (player.isPlaying) await player.pause();
      if (!_current(token)) return;
      await _toStart();
    }
    if (!_current(token)) return;
    _finished = false;
    await player.play();
    if (_current(token) && player.isPlaying) unawaited(_listenForEnd(token));
  }

  Future<void> toggle() async {
    if (!ready || busy) return;
    if (automatic) {
      if (_closingInput && !hasSession) return;
      await _run(hasSession ? (_) => _dropSession() : _startFollow);
    } else if (player.isPlaying) {
      await _run((_) => player.pause());
    } else {
      await _run(_playFixed);
    }
  }

  Future<void> restart() async {
    if (!canEdit) return;
    await _run((token) => _playFixed(token, rewind: true));
  }

  Future<void> stop() async {
    if (!canEdit) return;
    await _run((token) async {
      await player.pause();
      if (!_current(token)) return;
      _finished = false;
      await _toStart();
    });
  }

  Future<void> seek(double fraction) async {
    if (!canEdit || !fraction.isFinite) return;
    final target = fraction.clamp(0.0, 1.0);
    await _run((token) async {
      _finished = false;
      if (target == 1) await player.pause();
      if (!_current(token)) return;
      await player.seekTo(
        range.start + target * range.duration,
        includeEventsAtTarget: target == 0,
      );
      if (!_current(token)) return;
      _finished = target == 1;
      if (player.isPlaying) unawaited(_listenForEnd(token));
    });
  }

  void setSpeed(double value) {
    if (canEdit && value.isFinite) player.setSpeed(value);
  }

  Future<void> _startFollow(int token) async {
    _finished = false;
    _receivedNote = false;
    final input = _DeskInput(_inputFactory(), this);
    _input = input;
    final session = K478AdaptiveFollowSession(
      player: player,
      performerTracks: player.performerTracks,
      input: input,
      timeProvider: _followTime,
    );
    _session = session;
    bool owns() => !_disposed && identical(_session, session);
    session.onStateChanged = (_) {
      if (owns()) _refresh();
    };
    session.onTerminated = (_, error) {
      if (!owns()) return;
      unawaited(
        _run((_) async {
          await _dropSession();
          _notice = 'MIDI 连接已中断。检查琴和连接线，再重新开始。';
        }),
      );
    };
    try {
      await session.start();
      if (!_current(token) || !session.isActive) {
        await _dropSession();
        if (_current(token)) _notice = '启动时连接中断，请重新接琴。';
      }
    } on TimeoutException {
      await _dropSession();
      if (_current(token)) _notice = '连接超时。请重新接琴，或切换到固定速度。';
    } catch (_) {
      final found = input.state.isConnected;
      await _dropSession();
      if (_current(token)) {
        _notice = found
            ? '暂时无法开始跟随。请重新连接后再试。'
            : '未检测到电子琴。请用 USB 直连，或在演奏台配对蓝牙琴。';
      }
    }
  }

  Future<void> _dropSession() async {
    final session = _session;
    _session = null;
    _input?.cancelStart();
    _input = null;
    _receivedNote = false;
    await session?.dispose();
  }

  // 平台的 stop 必须等早先的 start 返回。此时仅禁用新的 MIDI 会话，
  // 已释放播放器的定速模式、谱页和导航不必等待原生设备。
  Future<void> _closeInput(MidiInput input) async {
    _closingInput = true;
    try {
      await input.dispose();
    } catch (_) {
      if (!_disposed && automatic) _notice = 'MIDI 设备未能正常关闭，请重新接琴。';
    } finally {
      _closingInput = false;
      _refresh();
    }
  }

  Future<void> pair() async {
    if (!canSwitch || !automatic || _closingInput) return;
    _pairingOpen = true;
    _notice = null;
    _refresh();
    try {
      await _pairing.showPairingSheet();
    } on BluetoothMidiPairingException catch (error) {
      _notice = error.message;
    } catch (_) {
      _notice = '暂时无法打开配对界面，请用 USB 直连电子琴。';
    } finally {
      _pairingOpen = false;
      _refresh();
    }
  }

  Future<void> suspend({bool background = false}) {
    final following = _followLocked;
    if (_disposed || (!hasSession && !player.isPlaying && !_busy)) {
      return Future.value();
    }
    // 先中止会话的输入等待，再排入清理，避免被平台的 start 阻塞。
    final releasing = _dropSession();
    final pausing = player.pause();
    return _run((token) async {
      await Future.wait([releasing, pausing]);
      if (background && following && _current(token)) {
        _notice = '已停止跟随，请重新开始。';
      }
    }, interrupt: true);
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    player.removeListener(_playerChanged);
    unawaited(_dropSession().whenComplete(player.dispose));
    super.dispose();
  }
}

/// 只在视图与原有会话之间观察输入。事件仍按原顺序交给会话，
/// 不引入第二份 MIDI 订阅，不改变音符、时间或跟随计算。
class _DeskInput implements MidiInput {
  _DeskInput(this.source, this.desk);
  final MidiInput source;
  final PracticeDesk desk;
  final _cancel = Completer<void>();

  void cancelStart() {
    if (!_cancel.isCompleted) _cancel.complete();
  }

  @override
  Future<void> start() => Future.any([
    source.start(),
    _cancel.future,
  ]).timeout(const Duration(seconds: 10));

  @override
  MidiInputState get state => source.state;

  @override
  Stream<MidiInputMessage> get messages => source.messages.map((message) {
    if (identical(desk._input, this) &&
        !desk._receivedNote &&
        message.isNoteOn) {
      desk._receivedNote = true;
      desk._refresh();
    }
    return message;
  });

  @override
  Stream<MidiInputState> get states => source.states.map((state) {
    if (identical(desk._input, this)) desk._refresh();
    return state;
  });

  @override
  Future<void> dispose() async {
    unawaited(desk._closeInput(source));
  }
}
