import 'prefs_store.dart';

class PrefsStoreImpl implements PrefsStore {
  final _values = <String, String>{};

  @override
  String? read(String key) => _values[key];

  @override
  void write(String key, String value) => _values[key] = value;
}
