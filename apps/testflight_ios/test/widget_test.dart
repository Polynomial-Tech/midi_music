import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:k478_practice/k478_practice.dart';
import 'package:k478_practice/src/core/follow_mode_controller.dart';

void main() {
  testWidgets('候选 host 显示 K.478 入口', (tester) async {
    await tester.pumpWidget(const K478PracticeApp());
    expect(find.text('K.478 排练'), findsOneWidget);
    expect(find.textContaining('钢琴四重奏'), findsOneWidget);
  });

  testWidgets('只展示与内置 MIDI 对应的 Rondo 分谱', (tester) async {
    await tester.pumpWidget(const K478PracticeApp());
    await tester.pump();

    await tester.ensureVisible(find.text('钢琴分谱'));
    await tester.tap(find.text('钢琴分谱'));
    await tester.pumpAndSettle();

    expect(find.text('Rondo 钢琴声部 · 1/9'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    expect(
      (image.image as AssetImage).assetName,
      'assets/scores/mozart_k478_piano_part/page-13.png',
    );
  });

  testWidgets('手动滑动、缩放、按钮翻页和再次打开分谱保持页码', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const K478PracticeApp());
    await tester.pump();
    await tester.ensureVisible(find.text('钢琴分谱'));
    await tester.tap(find.text('钢琴分谱'));
    await tester.pumpAndSettle();
    expect(find.text('Rondo 钢琴声部 · 1/9'), findsOneWidget);
    await tester.drag(find.byType(InteractiveViewer), const Offset(-310, 0));
    await tester.pumpAndSettle();
    expect(find.text('Rondo 钢琴声部 · 2/9'), findsOneWidget);
    await tester.tap(find.byIcon(CupertinoIcons.zoom_in));
    await tester.pumpAndSettle();
    expect(find.byIcon(CupertinoIcons.zoom_out), findsOneWidget);
    await tester.drag(find.byType(InteractiveViewer), const Offset(-310, 0));
    await tester.pumpAndSettle();
    expect(find.text('Rondo 钢琴声部 · 2/9'), findsOneWidget);
    await tester.tap(find.byIcon(CupertinoIcons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text('Rondo 钢琴声部 · 3/9'), findsOneWidget);
    await tester.tap(find.byIcon(CupertinoIcons.chevron_back));
    // 首页的离线音色仍可能在加载中，等待返回动画即可。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    await tester.tap(find.text('钢琴分谱'));
    await tester.pumpAndSettle();
    expect(find.text('Rondo 钢琴声部 · 3/9'), findsOneWidget);
    final asset = tester.widget<Image>(find.byType(Image)).image as AssetImage;
    expect(asset.assetName, endsWith('page-15.png'));
    expect(find.byIcon(CupertinoIcons.zoom_out), findsOneWidget);
    await tester.tap(find.byIcon(CupertinoIcons.zoom_out));
    await tester.pumpAndSettle();
    expect(find.byIcon(CupertinoIcons.zoom_in), findsOneWidget);
    for (var i = 3; i < 9; i++) {
      await tester.tap(find.byIcon(CupertinoIcons.chevron_right));
      await tester.pumpAndSettle();
    }
    expect(find.text('Rondo 钢琴声部 · 9/9'), findsOneWidget);
    final last = tester.widget<Image>(find.byType(Image)).image as AssetImage;
    expect(last.assetName, endsWith('page-21.png'));
    final next = find.ancestor(
      of: find.byIcon(CupertinoIcons.chevron_right),
      matching: find.byType(CupertinoButton),
    );
    expect(tester.widget<CupertinoButton>(next).onPressed, isNull);
  });

  testWidgets('三倍文本缩放下候选首页仍可构建', (tester) async {
    await tester.pumpWidget(
      const K478PracticeApp(textScalerOverride: TextScaler.linear(3)),
    );
    await tester.pump();

    // 导航栏标题会被 Cupertino 按系统规则限制缩放；验证首页正文确实
    // 收到了三倍 Dynamic Type，而不是仅靠页面可构建来声称覆盖。
    final displayTitle = find.text('钢琴四重奏\nK.478');
    expect(displayTitle, findsOneWidget);
    final textScaler = MediaQuery.textScalerOf(tester.element(displayTitle));
    expect(textScaler.scale(10), 30);
    expect(tester.takeException(), isNull);
  });

  test('USB 状态随拔出和重连更新，不把会话存在误作已连接', () {
    final disconnected = midiConnectionPresentation(
      sessionActive: true,
      isConnected: false,
      followState: FollowModeState.following,
    );
    final reconnected = midiConnectionPresentation(
      sessionActive: true,
      isConnected: true,
      primaryDeviceName: 'Digital Piano',
      followState: FollowModeState.following,
    );

    expect(disconnected.healthy, isFalse);
    expect(disconnected.label, 'CoreMIDI · 未检测到设备');
    expect(reconnected.healthy, isTrue);
    expect(reconnected.label, 'Digital Piano · 跟随中');
  });

  test('MIDI Session 启动中即锁住手动 transport', () {
    expect(
      isFollowTransportLocked(isStartingFollow: true, sessionActive: false),
      isTrue,
    );
    expect(
      isFollowTransportLocked(isStartingFollow: false, sessionActive: true),
      isTrue,
    );
    expect(
      isFollowTransportLocked(isStartingFollow: false, sessionActive: false),
      isFalse,
    );
  });
}
