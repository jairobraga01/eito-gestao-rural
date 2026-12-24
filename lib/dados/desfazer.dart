// "Desfazer" de um lançamento feito numa tela: guarda uma foto antes de abrir
// e, ao desfazer, volta só o que este aparelho mudou desde então.
import 'db.dart';

class FotoLancamento {
  FotoLancamento._(this._antes, this._mudados);

  /// Começa a anotar o que este aparelho grava a partir de agora.
  factory FotoLancamento.comecar() => FotoLancamento._(Db.fotoRasa(), Db.comecarRegistro());

  final Map<String, Map<String, Reg>> _antes;
  final Set<(String, String)> _mudados;

  /// Para de anotar. Devolve quantos registros mudaram.
  int terminar() {
    Db.pararRegistro(_mudados);
    return _mudados.length;
  }

  /// Volta cada registro mudado ao que era (apaga o que foi criado). Devolve quantos mudou.
  Future<int> desfazer() async {
    terminar();
    var n = 0;
    // Primeiro o que foi criado depois (apaga), depois o que foi mudado (volta).
    for (final (t, idTexto) in _mudados) {
      final id = int.tryParse(idTexto);
      if (id == null) continue;
      final velho = _antes[t]?[idTexto];
      final atual = Db.registro(t, id);
      if (velho == null) {
        if (atual != null) {
          await Db.excluir(t, id, lixeira: false);
          n++;
        }
      } else if (atual == null) {
        await Db.inserir(t, velho);
        n++;
      } else if (!_igual(atual, velho)) {
        await Db.atualizar(t, id, {
          for (final k in atual.keys)
            if (k != 'id' && !velho.containsKey(k)) k: null,
          for (final k in velho.keys)
            if (k != 'id') k: velho[k],
        });
        n++;
      }
    }
    return n;
  }
}

bool _igual(Reg a, Reg b) => a.length == b.length && a.keys.every((k) => '${a[k]}' == '${b[k]}');
