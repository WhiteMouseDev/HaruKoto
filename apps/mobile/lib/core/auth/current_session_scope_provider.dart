import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/providers/auth_provider.dart';

typedef AccountSessionKey = ({String owner, Object sessionId});
typedef AccountSessionScope = ({
  AccountSessionKey? key,
  AccountSessionKey? Function() readCurrent,
});

/// A live session identity for sensitive reads and in-memory caches. A token
/// refresh preserves the key, while logging in again creates a new key.
final currentSessionScopeProvider = Provider(watchSessionScope);

AccountSessionScope watchSessionScope(Ref ref) {
  final auth = ref.watch(authRepositoryProvider);
  AccountSessionKey? readCurrent() => _sessionKey(auth.currentSession);
  final key = readCurrent();

  // This scope may be held by a cache after its screens' watches pause.
  final changes = auth.authStateChanges.listen(
    (_) {
      if (ref.mounted && readCurrent() != key) {
        ref.invalidateSelf(asReload: true);
      }
    },
    onError: (Object _, StackTrace __) {
      // Auth state owns these errors. A temporary error may leave the key valid.
    },
  );
  ref.onDispose(() => unawaited(changes.cancel()));
  return (key: key, readCurrent: readCurrent);
}

final _fallbackSessionIds = Expando<Object>();

AccountSessionKey? _sessionKey(Session? session) {
  if (session == null) return null;
  try {
    final claim = decodeJwt(session.accessToken).payload.claims['session_id'];
    if (claim is String && claim.isNotEmpty) {
      return (owner: session.user.id, sessionId: claim);
    }
  } on AuthInvalidJwtException {
    // Without a stable ID, reuse is limited to the same live session object.
  }
  final fallbackId = _fallbackSessionIds[session] ??= Object();
  return (owner: session.user.id, sessionId: fallbackId);
}
