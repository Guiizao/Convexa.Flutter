// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;

import 'prefs_store.dart';

class PrefsStoreImpl implements PrefsStore {
  @override
  String? read(String key) {
    try {
      return html.window.localStorage[key];
    } catch (_) {
      // Aba anônima ou storage bloqueado: segue com o padrão.
      return null;
    }
  }

  @override
  void write(String key, String value) {
    try {
      html.window.localStorage[key] = value;
    } catch (_) {}
  }
}
