import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/preferencias_atalhos.dart';
import 'package:eito_gestao_rural/telas/atalhos_app.dart';
import 'package:eito_gestao_rural/telas/base.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    Db.papel.value = 'dono';
    PreferenciasAtalhos.escolhidos.value = null;
  });

  test('ids do catálogo não se repetem e os padrões existem', () {
    final ids = [for (final a in catalogoAtalhos) a.id];
    expect(ids.toSet().length, ids.length);
    for (final papel in ['dono', 'peao', 'veterinario', 'zootecnista', 'contador']) {
      Db.papel.value = papel;
      for (final id in atalhosDoPapel()) {
        expect(atalhoPorId(id), isNotNull, reason: '$papel: $id');
      }
    }
  });

  test('cada papel abre o painel com os seus atalhos', () {
    Db.papel.value = 'contador';
    expect(atalhosDoPainel().first.id, 'financeiro');
    expect(atalhosDoPainel().map((a) => a.id), isNot(contains('pesagem')));
    Db.papel.value = 'veterinario';
    expect(atalhosDoPainel().first.id, 'reproducao');
  });

  test('a escolha da pessoa vale no lugar do padrão, na ordem dela', () {
    PreferenciasAtalhos.escolher(['chuva', 'animais']);
    expect(atalhosDoPainel().map((a) => a.id), ['chuva', 'animais']);
    PreferenciasAtalhos.escolher(null);
    expect(atalhosDoPainel().first.id, 'animais');
  });

  test('Continuar guarda as últimas telas sem repetir', () {
    PreferenciasAtalhos.recentes.value = const [];
    PreferenciasAtalhos.anotar(secPesagem);
    PreferenciasAtalhos.anotar(secChuva);
    PreferenciasAtalhos.anotar(secPesagem);
    expect(PreferenciasAtalhos.recentes.value, [secPesagem, secChuva]);
    for (var i = 0; i < 10; i++) {
      PreferenciasAtalhos.anotar(i + 20);
    }
    expect(PreferenciasAtalhos.recentes.value.length, 6);
  });
}
