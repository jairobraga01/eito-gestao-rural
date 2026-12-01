// Código de barras dos medicamentos: o app guarda, para cada código lido
// (EAN da caixa ou o GTIN do DataMatrix), o produto, o tipo, a dose e a
// carência. Na próxima leitura, preenche tudo sozinho. Fica em
// config/codigos_barras e vale para toda a conta.
import 'db.dart';

String _t(Object? v) => v == null ? '' : '$v';

/// Código limpo para guardar: o GTIN de um DataMatrix GS1 ("(01)07891234567895…")
/// ou só os dígitos e letras do código lido.
String normalizarCodigo(String lido) {
  final s = lido.replaceAll(RegExp(r'[\x00-\x1F\s]'), '');
  final m = RegExp(r'^(?:\(01\)|01)(\d{14})').firstMatch(s);
  if (m != null && (s.startsWith('(01)') || s.length >= 16)) {
    // GTIN-14 com zero à esquerda é o mesmo EAN-13 da caixa.
    final g = m[1]!;
    return g.startsWith('0') ? g.substring(1) : g;
  }
  return s.replaceAll(RegExp(r'[^0-9A-Za-z]'), '');
}

Map<String, Reg> _todos() {
  final m = Db.registro('config', 'codigos_barras')?['itens'];
  return {
    if (m is Map)
      for (final e in m.entries)
        if (e.value is Map) '${e.key}': Map<String, Object?>.from(e.value as Map),
  };
}

/// Produto guardado para o código, ou null.
Reg? produtoDoCodigo(String lido) => _todos()[normalizarCodigo(lido)];

Future<void> guardarCodigo(String lido, {required String tipo, required String produto, String? dose, int? carencia}) =>
    Db.salvarConfig('codigos_barras', {
      'itens': {
        ..._todos(),
        normalizarCodigo(lido): {
          'tipo': tipo,
          'produto': produto,
          if (_t(dose).isNotEmpty) 'dose': dose,
          if (carencia != null) 'carencia': carencia,
        },
      },
    });
