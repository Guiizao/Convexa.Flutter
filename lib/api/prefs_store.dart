import 'prefs_store_io.dart' if (dart.library.html) 'prefs_store_web.dart';

// Preferências deste aparelho (tema e paleta). No web ficam no localStorage;
// nos testes, só em memória.
abstract class PrefsStore {
  factory PrefsStore() = PrefsStoreImpl;

  String? read(String key);
  void write(String key, String value);
}
