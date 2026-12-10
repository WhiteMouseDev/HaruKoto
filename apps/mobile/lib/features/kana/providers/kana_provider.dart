import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/auth/current_account_provider.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/dio_provider.dart';
import '../data/kana_repository.dart';
import '../data/models/kana_character_model.dart';
import '../data/models/kana_progress_model.dart';
import '../data/models/kana_stage_model.dart';

final kanaRepositoryProvider = Provider((ref) {
  final repository = KanaRepository(
      ref.watch(dioProvider), ref.watch(currentAccountReaderProvider));
  ref.onDispose(repository.dispose);
  return repository;
});

final kanaProgressProvider = FutureProvider.autoDispose<KanaProgressModel>(
  (ref) => _readForAccount(ref, (repository) => repository.fetchProgress()),
  retry: (_, __) => null,
);

final kanaStagesProvider =
    FutureProvider.autoDispose.family<List<KanaStageModel>, String>(
  (ref, type) =>
      _readForAccount(ref, (repository) => repository.fetchStages(type)),
  retry: (_, __) => null,
);

final kanaCharactersProvider =
    FutureProvider.autoDispose.family<List<KanaCharacterModel>, String>(
  (ref, type) =>
      _readForAccount(ref, (repository) => repository.fetchCharacters(type)),
  retry: (_, __) => null,
);

final kanaBasicCharactersProvider =
    FutureProvider.autoDispose.family<List<KanaCharacterModel>, String>(
  (ref, type) async {
    final characters = await _readForAccount(ref,
        (repository) => repository.fetchCharacters(type, category: 'basic'));
    if (ref.mounted) {
      // The catalog also contains personal progress. Local writes invalidate it;
      // this limit lets updates from another device appear on a later visit.
      final cache = ref.keepAlive();
      final expiry = Timer(const Duration(minutes: 5), cache.close);
      ref.onDispose(expiry.cancel);
    }
    return characters;
  },
  retry: (_, __) => null,
);

Future<T> _readForAccount<T>(
    Ref ref, Future<T> Function(KanaRepository) request) async {
  final owner = ref.watch(currentAccountIdProvider);
  final readOwner = ref.watch(currentAccountReaderProvider);
  if (owner == null || readOwner() != owner) {
    throw const ApiException(message: '학습 계정을 확인할 수 없어요.', statusCode: 401);
  }
  final result = await request(ref.watch(kanaRepositoryProvider));
  if (!ref.mounted || readOwner() != owner) {
    throw const ApiException(message: '학습 계정이 변경되었어요.', statusCode: 403);
  }
  return result;
}
