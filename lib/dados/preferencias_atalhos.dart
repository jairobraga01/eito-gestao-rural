// Preferências guardadas no aparelho: os atalhos escolhidos para o painel (e a
// ordem), as últimas telas abertas ("Continuar") e os ajustes de tela.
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

/// Ajustes de tela guardados no aparelho: letra grande e modo sol forte.
class PreferenciasTela {
  PreferenciasTela._();
  static const _chaveLetra = 'tela_letra_grande';
  static const _chaveSol = 'tela_sol_forte';
  static const _chaveInicio = 'tela_inicio_simples';
  static const _chaveEscura = 'tela_escura';
  static const _chaveCurral = 'tela_peao_curral';

  /// O app do peão abre direto no Modo Curral.
  static final peaoNoCurral = ValueNotifier<bool>(true);

  /// Cores escuras para usar à noite (o app inteiro com as cores trocadas;
  /// fotos e mapa continuam normais).
  static final escura = ValueNotifier<bool>(false);

  /// Início só com 6 botões grandes (Pesar, Vacinar, Nasceu, Morreu, Vendeu,
  /// Chuva), para o peão ou para quem não quer ver o resto.
  static final inicioSimples = ValueNotifier<bool>(false);

  /// Letras e botões 25% maiores (quem enxerga pouco ou usa luva no curral).
  static final letraGrande = ValueNotifier<bool>(false);

  /// Alto contraste para o sol do meio-dia: fundo branco, texto preto e em negrito.
  static final solForte = ValueNotifier<bool>(false);

  /// Quanto a letra cresce com a letra grande ligada.
  static const fatorLetraGrande = 1.25;

  static Future<void> ler() async {
    try {
      final p = await SharedPreferences.getInstance();
      letraGrande.value = p.getBool(_chaveLetra) ?? false;
      solForte.value = p.getBool(_chaveSol) ?? false;
      inicioSimples.value = p.getBool(_chaveInicio) ?? false;
      escura.value = p.getBool(_chaveEscura) ?? false;
      peaoNoCurral.value = p.getBool(_chaveCurral) ?? true;
    } catch (_) {}
  }

  static void mudarLetraGrande(bool v) {
    letraGrande.value = v;
    SharedPreferences.getInstance().then((p) => p.setBool(_chaveLetra, v)).catchError((Object _) => false);
  }

  static void mudarInicioSimples(bool v) {
    inicioSimples.value = v;
    SharedPreferences.getInstance().then((p) => p.setBool(_chaveInicio, v)).catchError((Object _) => false);
  }

  static void mudarEscura(bool v) {
    escura.value = v;
    SharedPreferences.getInstance().then((p) => p.setBool(_chaveEscura, v)).catchError((Object _) => false);
  }

  static void mudarPeaoNoCurral(bool v) {
    peaoNoCurral.value = v;
    SharedPreferences.getInstance().then((p) => p.setBool(_chaveCurral, v)).catchError((Object _) => false);
  }

  static void mudarSolForte(bool v) {
    solForte.value = v;
    SharedPreferences.getInstance().then((p) => p.setBool(_chaveSol, v)).catchError((Object _) => false);
  }
}
