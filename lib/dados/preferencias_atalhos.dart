// Preferências dos atalhos guardadas no aparelho: os atalhos escolhidos para o
// painel (e a ordem) e as últimas telas abertas ("Continuar").
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PreferenciasAtalhos {
  PreferenciasAtalhos._();
  static const _chaveEscolhidos = 'atalhos_painel';
  static const _chaveRecentes = 'atalhos_recentes';

  /// Atalhos do painel escolhidos pela pessoa, em ordem (null = os do papel).
  static final escolhidos = ValueNotifier<List<String>?>(null);

  /// Seções abertas por último, da mais nova para a mais velha.
  static final recentes = ValueNotifier<List<int>>(const []);

  static bool _lido = false;

  static Future<void> ler() async {
    if (_lido) return;
    _lido = true;
    try {
      final p = await SharedPreferences.getInstance();
      escolhidos.value = p.getStringList(_chaveEscolhidos);
      recentes.value = [for (final t in p.getStringList(_chaveRecentes) ?? const <String>[]) ?int.tryParse(t)];
    } catch (_) {}
  }

  static void _gravar(void Function(SharedPreferences p) f) =>
      SharedPreferences.getInstance().then(f).catchError((Object _) {});

  /// Guarda a escolha (null volta para os atalhos do papel).
  static void escolher(List<String>? ids) {
    escolhidos.value = ids;
    _gravar((p) => ids == null ? p.remove(_chaveEscolhidos) : p.setStringList(_chaveEscolhidos, ids));
  }

  /// Anota a seção aberta (guarda as 6 últimas, sem repetir).
  static void anotar(int secao, {int maximo = 6}) {
    final nova = [secao, ...recentes.value.where((s) => s != secao)].take(maximo).toList();
    if (listEquals(nova, recentes.value)) return;
    recentes.value = nova;
    _gravar((p) => p.setStringList(_chaveRecentes, [for (final s in nova) '$s']));
  }
}
