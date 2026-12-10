import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/network/api_exception.dart';
import 'package:harukoto_mobile/core/theme/text_theme.dart';
import 'package:harukoto_mobile/features/kana/data/kana_repository.dart';
import 'package:harukoto_mobile/features/kana/data/models/kana_character_model.dart';
import 'package:harukoto_mobile/features/kana/presentation/kana_chart_page.dart';
import 'package:harukoto_mobile/features/kana/presentation/widgets/kana_chart_grid.dart';
import 'package:harukoto_mobile/features/kana/providers/kana_provider.dart';
import 'package:harukoto_mobile/shared/widgets/tts_play_button.dart';

void main() {
  testWidgets('temporary refresh keeps the chart and retry in place',
      (tester) async {
    var data = Future.value(_characters('HIRAGANA'));
    await _pumpChart(tester,
        load: (type) async => type == 'HIRAGANA' ? data : _characters(type));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(KanaChartPage)),
    );
    final provider = kanaBasicCharactersProvider('HIRAGANA');
    final grid = find.byType(KanaChartGrid);
    final position = tester.getTopLeft(grid);

    final failure = Completer<List<KanaCharacterModel>>();
    data = failure.future;
    container.invalidate(provider);
    await tester.pump();
    expect(find.text('か'), findsWidgets);
    failure.completeError(const ApiException(message: '오류', statusCode: 503));
    await tester.pumpAndSettle();
    final retry = find.byTooltip('가나 차트 갱신 실패. 다시 불러오기');
    expect(retry, findsOneWidget);
    expect(find.text('か'), findsWidgets);
    expect(tester.getTopLeft(grid), position);

    data = Future.value(_characters('HIRAGANA'));
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(tester.getTopLeft(grid), position);

    final denied = Completer<List<KanaCharacterModel>>();
    data = denied.future;
    container.invalidate(provider);
    await tester.pump();
    denied.completeError(const ApiException(message: '오류', statusCode: 403));
    await tester.pumpAndSettle();
    expect(grid, findsNothing);
    expect(find.text('히라가나를 불러오지 못했어요.'), findsOneWidget);
  });

  testWidgets('reopening the chart reuses only a fresh same-account read',
      (tester) async {
    var owner = 'chart-account';
    final repository = _ChartRepository(() => owner);
    final container = ProviderContainer(overrides: [
      currentAccountIdProvider.overrideWith((ref) => owner),
      currentAccountReaderProvider.overrideWithValue(() => owner),
      kanaRepositoryProvider.overrideWithValue(repository),
    ]);
    Future<void> show(Widget page) async {
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: page),
      ));
      await tester.pumpAndSettle();
    }

    try {
      await show(const KanaChartPage());
      expect(repository.calls, [
        ('chart-account', 'HIRAGANA', 'basic'),
        ('chart-account', 'KATAKANA', 'basic'),
      ]);
      expect(find.text('か'), findsWidgets);
      await show(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
      await show(const KanaChartPage());
      expect(repository.calls, hasLength(2));
      expect(find.text('か'), findsWidgets);

      await show(const SizedBox());
      await tester.pump(const Duration(minutes: 5));
      await show(const KanaChartPage());
      expect(repository.calls, hasLength(4));
      expect(find.text('か'), findsWidgets);

      owner = 'new-account';
      container.invalidate(currentAccountIdProvider);
      await tester.pumpAndSettle();
      expect(find.text('か'), findsNothing);
      expect(find.text('계정을 확인한 뒤 가나 차트를 다시 열어 주세요.'), findsOneWidget);

      await show(const SizedBox());
      await show(const KanaChartPage());
      expect(repository.calls.where((request) => request.$1 == owner), [
        ('new-account', 'HIRAGANA', 'basic'),
        ('new-account', 'KATAKANA', 'basic'),
      ]);
      expect(find.text('か'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    }
  });

  testWidgets('pending characters preserve the grid dimensions without cells',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final hiragana = Completer<List<KanaCharacterModel>>();
    await _pumpChart(
      tester,
      load: (type) async =>
          type == 'HIRAGANA' ? await hiragana.future : _characters(type),
    );

    final grid = find.byType(KanaChartGrid);
    final pendingSize = tester.getSize(grid);
    expect(find.bySemanticsLabel('히라가나 표를 불러오는 중'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('문자 상세')), findsNothing);
    expect(find.text('か'), findsNothing);

    hiragana.complete(_characters('HIRAGANA'));
    await tester.pumpAndSettle();
    expect(tester.getSize(grid), pendingSize);
    expect(find.bySemanticsLabel('히라가나 표를 불러오는 중'), findsNothing);
    expect(find.bySemanticsLabel('か, 카, 미학습, 문자 상세'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('both scripts place Korean readings on axes and keep real cells',
      (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await _pumpChart(tester, load: (type) async => _characters(type));
      expect(find.text('가나 차트'), findsOneWidget);
      expect(find.bySemanticsLabel('い, 이'), findsOneWidget);
      expect(find.bySemanticsLabel('か, 카'), findsOneWidget);
      expect(find.bySemanticsLabel('カ, 카'), findsNothing);

      final ordinary = find.bySemanticsLabel('か, 카, 미학습, 문자 상세');
      final nasal = find.bySemanticsLabel('ん, 받침 소리, 미학습, 문자 상세');
      expect(tester.getSize(nasal).width,
          greaterThan(5 * tester.getSize(ordinary).width));
      expect(find.text('偽'), findsNothing); // No kana in the YA/I position.

      await tester.tap(find.text('가타카나'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('イ, 이'), findsOneWidget);
      expect(find.bySemanticsLabel('カ, 카'), findsOneWidget);
      expect(find.bySemanticsLabel('か, 카'), findsNothing);
      expect(find.bySemanticsLabel('ン, 받침 소리, 미학습, 문자 상세'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('カ, 카, 미학습, 문자 상세'));
      await tester.pumpAndSettle();
      expect(find.text('문자 상세'), findsOneWidget);
      expect(find.text('대응 히라가나'), findsOneWidget);
      expect(
          tester.widget<TtsPlayButton>(find.byType(TtsPlayButton)).text, 'カ');
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('an error in the other script does not hide the active chart',
      (tester) async {
    var katakanaAttempts = 0;
    await _pumpChart(tester, load: (type) async {
      if (type == 'KATAKANA' && ++katakanaAttempts == 1) {
        throw StateError('Offline');
      }
      return _characters(type);
    });
    expect(find.text('가나 차트'), findsOneWidget);
    expect(find.text('か'), findsNWidgets(2));
    expect(find.text('다시 시도'), findsNothing);

    await tester.tap(find.text('가타카나'));
    await tester.pumpAndSettle();
    expect(find.text('가타카나를 불러오지 못했어요.'), findsOneWidget);
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(katakanaAttempts, 2);
    expect(find.text('カ'), findsNWidgets(2));
    expect(find.text('다시 시도'), findsNothing);
  });

  for (final (size, scale) in [
    (const Size(375, 812), TextScaler.noScaling),
    (const Size(320, 640), const TextScaler.linear(2)),
  ]) {
    for (final status in ['loaded', 'empty', 'failed']) {
      testWidgets('counterpart $status keeps the detail at ${size.width}dp',
          (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final semantics = tester.ensureSemantics();
        try {
          final katakana = Completer<List<KanaCharacterModel>>();
          await _pumpChart(
            tester,
            load: (type) async => type == 'KATAKANA'
                ? await katakana.future
                : _characters('HIRAGANA'),
            textScaler: scale,
            boldText: size.width == 320,
          );
          await tester.tap(find.bySemanticsLabel('か, 카, 미학습, 문자 상세'));
          await tester.pumpAndSettle();

          final card = find.byKey(const ValueKey('kana-character-detail-card'));
          final counterpartSlot =
              find.byKey(const ValueKey('kana-counterpart-slot'));
          final title = find.text('문자 상세');
          final cardTop = tester.getTopLeft(card).dy;
          final titleTop = tester.getTopLeft(title).dy;
          final slotRect = tester.getRect(counterpartSlot);
          expect(find.text('불러오는 중'), findsOneWidget);

          switch (status) {
            case 'loaded':
              katakana.complete(_characters('KATAKANA'));
            case 'empty':
              katakana.complete(const []);
            case 'failed':
              katakana.completeError(StateError('Offline'));
          }
          await tester.pumpAndSettle();

          expect(tester.getTopLeft(card).dy, cardTop);
          expect(tester.getTopLeft(title).dy, titleTop);
          expect(tester.getRect(counterpartSlot), slotRect);
          expect(find.text('불러오는 중'), findsNothing);
          expect(find.text('대응 가타카나'), findsOneWidget);
          expect(
            find.text(switch (status) {
              'loaded' => 'カ',
              'empty' => '대응 문자 없음',
              _ => '불러오기 실패',
            }),
            findsOneWidget,
          );
          expect(
            tester.widget<TtsPlayButton>(find.byType(TtsPlayButton)).text,
            'か',
          );
          expect(tester.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      });
    }
  }

  testWidgets('matches the 375dp chart geometry and text styles',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _pumpChart(
      tester,
      load: (type) async => _characters(type),
      topInset: 44,
    );

    final grid = tester.getRect(find.byType(KanaChartGrid));
    expect(grid.left, 20);
    expect(grid.top, 174);
    expect(grid.width, 335);

    final kana = tester.widget<Text>(find.text('あ').last);
    expect(kana.style?.fontFamily, redesignFontFamily);
    expect(kana.style?.fontSize, 15);
    expect(kana.style?.fontWeight, FontWeight.w500);
    expect(kana.style?.height, 1.5);
    expect(kana.style?.letterSpacing, -0.375);

    final axisKana = tester.widget<Text>(find.text('あ').first);
    final axisReading = tester.widget<Text>(find.text('아').first);
    expect(axisKana.style?.fontFamily, redesignJapaneseFontFamily);
    expect(axisKana.style?.fontSize, 13);
    expect(axisKana.style?.fontWeight, FontWeight.w400);
    expect(axisReading.style?.fontFamily, redesignJapaneseFontFamily);
    expect(axisReading.style?.fontSize, 11);
    expect(axisReading.style?.fontWeight, FontWeight.w400);

    for (final title in ['히라가나', '가타카나']) {
      final tab = tester.widget<TextButton>(
        find.widgetWithText(TextButton, title),
      );
      final tabStyle = tab.style?.textStyle?.resolve({});
      expect(tabStyle?.fontSize, 13);
      expect(tabStyle?.fontWeight, FontWeight.w500);
    }
  });

  testWidgets('320px 2x bold dark chart keeps the last column reachable',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final semantics = tester.ensureSemantics();
    try {
      await _pumpChart(
        tester,
        load: (type) async => _characters(type),
        brightness: Brightness.dark,
        textScaler: const TextScaler.linear(2),
        boldText: true,
      );
      final waFinal = find.bySemanticsLabel('を, 오, 미학습, 문자 상세');
      await tester.ensureVisible(waFinal);
      await tester.pumpAndSettle();
      expect(waFinal.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });
}

Future<void> _pumpChart(
  WidgetTester tester, {
  required Future<List<KanaCharacterModel>> Function(String type) load,
  Brightness brightness = Brightness.light,
  TextScaler textScaler = TextScaler.noScaling,
  bool boldText = false,
  double topInset = 0,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: (attempt, error) => null,
      overrides: [
        currentAccountIdProvider.overrideWithValue('chart-account'),
        currentAccountReaderProvider.overrideWithValue(() => 'chart-account'),
        for (final type in ['HIRAGANA', 'KATAKANA'])
          kanaBasicCharactersProvider(type).overrideWith((ref) => load(type)),
      ],
      child: MaterialApp(
        theme: ThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: textScaler,
            boldText: boldText,
            padding: EdgeInsets.only(top: topInset),
          ),
          child: child!,
        ),
        home: const KanaChartPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _ChartRepository extends Fake implements KanaRepository {
  _ChartRepository(this.readOwner);

  final String Function() readOwner;
  final calls = <(String, String, String?)>[];

  @override
  Future<List<KanaCharacterModel>> fetchCharacters(String type,
      {String? category}) async {
    final owner = readOwner();
    calls.add((owner, type, category));
    return owner == 'chart-account' ? _characters(type) : [];
  }
}

List<KanaCharacterModel> _characters(String type) {
  final katakana = type == 'KATAKANA';
  final records = [
    ('a', 'a', katakana ? 'ア' : 'あ', 'a', '아'),
    ('ka', 'a', katakana ? 'カ' : 'か', 'ka', '카'),
    ('ya', 'i', '偽', 'yi', '이'),
    ('wa', 'o', katakana ? 'ヲ' : 'を', 'wo', '오'),
    ('n', 'a', katakana ? 'ン' : 'ん', 'n', 'ん'),
  ];
  return [
    for (final (row, column, character, romaji, pronunciation) in records)
      KanaCharacterModel(
        id: '$type-$romaji',
        kanaType: type,
        character: character,
        romaji: romaji,
        pronunciation: pronunciation,
        row: row,
        column: column,
        strokeCount: 1,
        category: 'basic',
        order: 1,
      ),
  ];
}
