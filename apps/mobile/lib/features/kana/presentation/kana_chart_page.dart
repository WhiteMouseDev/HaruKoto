import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/colors.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/text_theme.dart';
import '../../../shared/widgets/app_error_retry.dart';
import '../../../shared/widgets/app_segmented_tabs.dart';
import '../data/models/kana_character_model.dart';
import '../providers/kana_provider.dart';
import 'widgets/kana_character_card.dart';
import 'widgets/kana_chart_grid.dart';

class KanaChartPage extends ConsumerStatefulWidget {
  const KanaChartPage({super.key});

  @override
  ConsumerState<KanaChartPage> createState() => _KanaChartPageState();
}

class _KanaChartPageState extends ConsumerState<KanaChartPage> {
  static const _types = ['HIRAGANA', 'KATAKANA'];
  static const _labels = ['히라가나', '가타카나'];
  late final String? _owner;
  int _selectedIndex = 0;
  final _snapshots = <String, List<KanaCharacterModel>>{};

  @override
  void initState() {
    super.initState();
    _owner = ref.read(currentAccountReaderProvider)();
  }

  bool get _isCurrent =>
      mounted &&
      _owner != null &&
      ref.read(currentAccountIdProvider) == _owner &&
      ref.read(currentAccountReaderProvider)() == _owner;

  void _remember(String type, AsyncValue<List<KanaCharacterModel>> read) {
    if (read.hasError && !isTemporaryReadFailure(read.error)) {
      _snapshots.remove(type);
    } else if (!read.isLoading) {
      final fresh = read.asData?.value;
      if (fresh != null) _snapshots[type] = fresh;
    }
  }

  void _retry(String type) {
    if (!_isCurrent || type != _types[_selectedIndex]) return;
    final provider = kanaBasicCharactersProvider(type);
    if (!ref.read(provider).isLoading) ref.invalidate(provider);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(currentAccountIdProvider);
    // Prefetch both scripts so each detail card can show its counterpart.
    final activeType = _types[_selectedIndex];
    final activeProvider = kanaBasicCharactersProvider(activeType);
    final active = _isCurrent ? ref.watch(activeProvider) : null;
    if (active != null) {
      final otherType = _types[1 - _selectedIndex];
      _remember(activeType, active);
      _remember(otherType, ref.watch(kanaBasicCharactersProvider(otherType)));
    } else {
      _snapshots.clear();
    }
    final characters = _snapshots[activeType];
    final displayed = characters == null ? active : AsyncData(characters);
    final refreshFailed = characters != null &&
        active?.isLoading == false &&
        isTemporaryReadFailure(active?.error);
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final foreground =
        light ? AppColors.redesignForeground : theme.colorScheme.onSurface;

    return Scaffold(
      backgroundColor: light ? Colors.white : theme.colorScheme.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(
                top: 8,
                end: 20,
                bottom: 2,
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 52,
                    child: IconButton(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      icon: const Icon(LucideIcons.arrowLeft, size: 20),
                      color: foreground,
                      onPressed: () => context.pop(),
                      tooltip:
                          MaterialLocalizations.of(context).backButtonTooltip,
                    ),
                  ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          '가나 차트',
                          style: TextStyle(
                            fontFamily: redesignFontFamily,
                            fontSize: 20,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.5,
                            color: foreground,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (refreshFailed)
                    IconButton(
                      tooltip: '가나 차트 갱신 실패. 다시 불러오기',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _retry(activeType),
                      icon: const Icon(LucideIcons.rotateCw, size: 18),
                    )
                  else
                    const SizedBox(width: 40),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppSegmentedTabs(
                labels: _labels,
                compact: true,
                labelFontWeight: FontWeight.w500,
                selectedIndex: _selectedIndex,
                onChanged: (index) {
                  if (_isCurrent) setState(() => _selectedIndex = index);
                },
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: displayed?.when(
                    loading: () => _chartViewport(
                      activeType,
                      Semantics(
                        label: '${_labels[_selectedIndex]} 표를 불러오는 중',
                        liveRegion: true,
                        excludeSemantics: true,
                        child: KanaChartGrid.loading(
                            katakana: activeType == 'KATAKANA'),
                      ),
                    ),
                    error: (error, stackTrace) => AppErrorRetry(
                      message: '${_labels[_selectedIndex]}를 불러오지 못했어요.',
                      onRetry: () => _retry(activeType),
                    ),
                    data: (characters) => characters.isEmpty
                        ? Center(
                            child: Text('표시할 ${_labels[_selectedIndex]}가 없어요.'),
                          )
                        : _chartViewport(
                            activeType,
                            KanaChartGrid(
                              characters: characters,
                              katakana: activeType == 'KATAKANA',
                              onCharacterTap: (character) =>
                                  _showCharacterSheet(context, character),
                            ),
                          ),
                  ) ??
                  const Center(child: Text('계정을 확인한 뒤 가나 차트를 다시 열어 주세요.')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chartViewport(String type, Widget child) => SingleChildScrollView(
        key: ValueKey(type),
        primary: false,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: child,
      );

  void _showCharacterSheet(
    BuildContext context,
    KanaCharacterModel character,
  ) {
    if (!_isCurrent) return;
    final owner = _owner;
    final otherType =
        character.kanaType == 'HIRAGANA' ? 'KATAKANA' : 'HIRAGANA';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Consumer(
        builder: (context, ref, child) {
          if (ref.watch(currentAccountIdProvider) != owner ||
              ref.watch(currentAccountReaderProvider)() != owner) {
            return const SafeArea(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('계정이 변경되었어요. 가나 차트를 다시 열어 주세요.'),
              ),
            );
          }
          final other = ref.watch(kanaBasicCharactersProvider(otherType));
          final counterpartData =
              other.hasError && !isTemporaryReadFailure(other.error)
                  ? null
                  : other.value ?? _snapshots[otherType];
          final counterpart = counterpartData
              ?.where((kana) => kana.romaji == character.romaji)
              .firstOrNull;
          final failed = other.hasError && (!other.isLoading || other.retrying);
          return SingleChildScrollView(
            child: KanaCharacterCard(
              key: const ValueKey('kana-character-detail-card'),
              character: character,
              correspondingCharacter: counterpart,
              counterpartStatus: failed
                  ? KanaCounterpartStatus.failed
                  : other.isLoading
                      ? KanaCounterpartStatus.loading
                      : KanaCounterpartStatus.empty,
            ),
          );
        },
      ),
    );
  }
}
