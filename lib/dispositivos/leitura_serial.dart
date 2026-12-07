// Entende o que chega de um bastão ou de uma balança ligados direto por
// Bluetooth (BLE). Cada aparelho manda as linhas de um jeito:
// - bastão: o número do brinco eletrônico (ISO 11784/85: 15 dígitos, às
//   vezes com espaço ou traço entre o país e o número, ou com prefixo);
// - balança: o peso o tempo todo ("ST,GS,+00450.0kg", "  450 kg", "w0450.5").
//   O peso só vale quando estabiliza: o mesmo valor várias vezes seguidas.

/// Leituras iguais seguidas para considerar o peso estável.
const leiturasEstaveis = 3;

class LeituraSerial {
  double? _ultimoPeso;
  int _iguais = 0;
  double? _entregue;

  /// Como [receber], mas entende também a linha dos indicadores que leem o
  /// bastão e a balança juntos: brinco e peso no mesmo registro, separados
  /// por vírgula, ponto e vírgula, tab ou barra ("982000412345678,450.5").
  /// Devolve o que entregar ao app, na ordem: brinco e depois peso.
  List<String> receberTodas(String linha) {
    final l = linha.trim();
    if (l.isEmpty) return const [];
    final campos = l.split(RegExp(r'[,;\t|]'));
    if (campos.length >= 2) {
      String? brinco;
      double? peso;
      for (final c in campos) {
        final d = c.trim().replaceAll(RegExp(r'[\s\-_]'), '').replaceAll(RegExp(r'^[A-Za-z]+'), '');
        if (brinco == null && RegExp(r'^\d{15}$').hasMatch(d)) {
          brinco = d;
          continue;
        }
        final m = RegExp(r'^\s*\+?(\d{1,5}(?:[.,]\d{1,3})?)\s*(kg)?\s*$', caseSensitive: false).firstMatch(c);
        if (peso == null && m != null && (m[2] != null || m[1]!.contains(RegExp(r'[.,]')))) {
          final v = double.tryParse(m[1]!.replaceAll(',', '.'));
          if (v != null && v > 5) peso = v;
        }
      }
      if (brinco != null && peso != null) {
        _zerarPeso();
        return [brinco, peso % 1 == 0 ? peso.toInt().toString() : peso.toString()];
      }
    }
    final r = receber(linha);
    return r == null ? const [] : [r];
  }

  /// Recebe uma linha do aparelho. Devolve o texto para o app (brinco ou
  /// peso, como se tivesse sido digitado) ou null se ainda não há o que entregar.
  String? receber(String linha) {
    final l = linha.trim();
    if (l.isEmpty) return null;

    // Brinco eletrônico: 15 dígitos seguidos depois de tirar espaços e traços.
    final digitos = l.replaceAll(RegExp(r'[\s\-_.]'), '');
    final brinco = RegExp(r'(\d{15})').firstMatch(digitos.replaceAll(RegExp(r'^[A-Za-z]+'), ''));
    if (brinco != null && !RegExp(r'kg|lb', caseSensitive: false).hasMatch(l)) {
      _zerarPeso();
      return brinco[1];
    }

    // Peso: primeiro número com até 5 dígitos inteiros.
    final m = RegExp(r'([+-]?\d{1,5}(?:[.,]\d{1,3})?)').firstMatch(l.replaceAll(RegExp(r'^[^\d+-]+'), ''));
    if (m == null) return null;
    final peso = double.tryParse(m[1]!.replaceAll(',', '.'));
    if (peso == null) return null;
    final instavel = RegExp(r'\bUS\b|\bMO\b|motion|instav', caseSensitive: false).hasMatch(l);
    if (peso <= 5) {
      // Balança vazia: libera para entregar o próximo animal, mesmo de peso igual.
      _zerarPeso();
      return null;
    }
    if (instavel) {
      _iguais = 0;
      _ultimoPeso = peso;
      return null;
    }
    if (_ultimoPeso != null && (peso - _ultimoPeso!).abs() < 0.05) {
      _iguais++;
    } else {
      _iguais = 1;
      _ultimoPeso = peso;
    }
    final estavelPorAviso = RegExp(r'\bST\b|stable|estav', caseSensitive: false).hasMatch(l) && _iguais >= 2;
    if ((_iguais >= leiturasEstaveis || estavelPorAviso) && _entregue != peso) {
      _entregue = peso;
      return peso % 1 == 0 ? peso.toInt().toString() : peso.toString();
    }
    return null;
  }

  void _zerarPeso() {
    _ultimoPeso = null;
    _iguais = 0;
    _entregue = null;
  }
}
