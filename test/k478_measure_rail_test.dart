import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:midi_music/core/midi/midi_parser.dart';
import 'package:midi_music/core/notation/k478_score_alignment.dart';
import 'package:midi_music/ui/widgets/k478_measure_rail.dart';

void main() {
  late K478ScoreAlignment alignment;

  setUpAll(() {
    final bytes = File(
      'assets/midi/mozart_k478_piano_quartet.mid',
    ).readAsBytesSync();
    alignment = K478ScoreAlignment.compile(
      MidiFileParser().parseBytes(
        bytes,
        fileName: 'mozart_k478_piano_quartet.mid',
      ),
    );
  });

  testWidgets('点小节会请求跳到该小节', (tester) async {
    final selected = <int>[];
    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: K478MeasureRail(
            alignment: alignment,
            currentOrdinal: 1,
            onMeasureSelected: selected.add,
          ),
        ),
      ),
    );

    expect(find.text('第 1 小节'), findsOneWidget);
    await tester.tap(find.byKey(const Key('k478-measure-2')));
    await tester.pump();

    expect(selected, [2]);
  });

  testWidgets('跟随进行中不接受小节点选', (tester) async {
    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: K478MeasureRail(alignment: alignment, currentOrdinal: 3),
        ),
      ),
    );

    expect(find.text('第 3 小节'), findsOneWidget);
    expect(find.textContaining('跟随进行中'), findsOneWidget);
    final button = tester.widget<CupertinoButton>(
      find.byKey(const Key('k478-measure-3')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('窄屏大字下仍可在曲尾看到当前小节并选择上一小节', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final selected = <int>[];
    await tester.pumpWidget(
      CupertinoApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: CupertinoPageScaffold(
            child: K478MeasureRail(
              alignment: alignment,
              currentOrdinal: 360,
              onMeasureSelected: selected.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byKey(const Key('k478-measure-359'));
    expect(find.text('第 360 小节'), findsOneWidget);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
    await tester.tap(button);
    expect(selected, [359]);
    expect(tester.takeException(), isNull);
  });
}
