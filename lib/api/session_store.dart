import 'session_store_io.dart'
    if (dart.library.html) 'session_store_web.dart';

// No web guardo os tokens no localStorage. Nos testes, que rodam fora do
// navegador, a sessão fica só em memória.
abstract class SessionStore {
  factory SessionStore() = SessionStoreImpl;

  String? get accessToken;
  String? get refreshToken;

  void save({required String accessToken, required String refreshToken});
  void updateAccessToken(String accessToken);
  void clear();

  bool get hasSession {
    final rt = refreshToken;
    return rt != null && rt.isNotEmpty;
  }
}
