// Lixeira: o que foi apagado neste aparelho fica guardado por 30 dias e
// volta com um toque (o animal e tudo o que foi junto: pesagens, vacinas...).
import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../util/util.dart';
import 'db.dart';
import 'historico.dart';

class ItemLixeira {
  ItemLixeira({required this.quando, required this.titulo, required this.registros});

  /// Quando foi apagado (ISO).
  final String quando;

  /// "Animal 123", "Pesagem", "Conta Energia"...
  final String titulo;

  /// Tabela, id e como estava antes (null = não existia).
  final List<(String, String, Reg?)> registros;

  Map<String, Object?> toJson() => {
        'quando': quando,
        'titulo': titulo,
        'registros': [for (final (t, id, v) in registros) {'t': t, 'id': id, 'v': v}],
      };

  static ItemLixeira deJson(Map<String, Object?> j) => ItemLixeira(
        quando: '${j['quando']}',
        titulo: '${j['titulo']}',
        registros: [
          for (final r in (j['registros'] as List? ?? const []))
            if (r is Map)
              ('${r['t']}', '${r['id']}', r['v'] is Map ? Map<String, Object?>.from(r['v'] as Map) : null),
        ],
      );
}

class Lixeira {
  Lixeira._();
  static const _chave = 'lixeira';
  static const dias = 30;
  static const maximo = 100;

  static final itens = ValueNotifier<List<ItemLixeira>>(const []);

  /// Título do item: tipo do registro e o nome/brinco/descrição dele.
  static String tituloDe(String tabela, Reg r) {
    final tipo = nomesTabela[tabela] ?? tabela;
    final nome = tabela == 'animais'
        ? rotulo(r)
        : txt(r['nome'] ?? r['descricao'] ?? r['produto'] ?? r['data'] ?? '');
    return nome.isEmpty ? tipo : '$tipo · $nome';
  }

  /// Liga a Lixeira às exclusões do Db e lê o que já estava guardado.
  static Future<void> ligar() async {
    Db.aoExcluir = (tabela, apagado, antes) => guardar(ItemLixeira(
          quando: DateTime.now().toIso8601String(),
          titulo: tituloDe(tabela, apagado),
          registros: [for (final e in antes.entries) (e.key.$1, e.key.$2, e.value)],
        ));
    try {
      final p = await SharedPreferences.getInstance();
      final l = jsonDecode(p.getString(_chave) ?? '[]') as List;
      itens.value = [for (final j in l) if (j is Map) ItemLixeira.deJson(Map<String, Object?>.from(j))];
    } catch (_) {}
  }

  static List<ItemLixeira> _podar(List<ItemLixeira> l) {
    final limite = DateTime.now().subtract(const Duration(days: dias)).toIso8601String();
    return l.where((i) => i.quando.compareTo(limite) >= 0).take(maximo).toList();
  }

  /// Tira o que passou do prazo e, com ele, as fotos que estavam guardadas.
  static void limparVencidos() {
    final antes = itens.value, ficam = _podar(antes);
    if (ficam.length == antes.length) return;
    itens.value = ficam;
    _largarFotos(antes.where((i) => !ficam.contains(i)));
    _salvar();
  }

  static void _largarFotos(Iterable<ItemLixeira> saem) {
    // O mesmo animal pode estar em outro item que continua aqui.
    final ficam = {for (final i in itens.value) for (final (t, id, _) in i.registros) (t, id)};
    Db.apagarFotosDe([for (final i in saem) for (final (t, id, _) in i.registros) if (!ficam.contains((t, id))) (t, id)]);
  }

  static void guardar(ItemLixeira i) {
    itens.value = [i, ...itens.value];
    limparVencidos();
    _salvar();
    _oferecerDesfazer(i);
  }

  /// Logo depois de apagar, um aviso com "Desfazer" traz o item de volta na hora.
  /// Espera um pouco para ficar por cima do aviso da própria tela.
  static void _oferecerDesfazer(ItemLixeira i) {
    Timer(const Duration(milliseconds: 400), () {
      final m = mensageiro.currentState;
      if (m == null) return;
      m
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('Apagado: ${i.titulo}'),
          duration: const Duration(seconds: 8),
          persist: false, // com botão, o padrão é ficar até a pessoa fechar
          action: SnackBarAction(label: 'Desfazer', onPressed: () => restaurar(i)),
        ));
    });
  }

  static void _salvar() {
    final texto = jsonEncode([for (final i in itens.value) i.toJson()], toEncodable: (o) => '$o');
    SharedPreferences.getInstance().then((p) => p.setString(_chave, texto)).catchError((Object _) => false);
  }

  /// Volta tudo o que a exclusão apagou ou mudou. Devolve quantos registros voltaram.
  static Future<int> restaurar(ItemLixeira i) async {
    var n = 0;
    for (final (t, idTexto, velho) in i.registros) {
      final id = int.tryParse(idTexto);
      if (id == null || velho == null) continue;
      final atual = Db.registro(t, id);
      if (atual == null) {
        await Db.inserir(t, velho);
      } else {
        await Db.atualizar(t, id, {for (final k in velho.keys) if (k != 'id') k: velho[k]});
      }
      n++;
    }
    itens.value = [for (final x in itens.value) if (!identical(x, i)) x];
    _salvar();
    return n;
  }

  /// Tira da lixeira de vez (não dá mais para voltar).
  static void esvaziar() {
    final saem = itens.value;
    itens.value = const [];
    _largarFotos(saem);
    _salvar();
  }
}
