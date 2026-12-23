import 'dart:io';

import 'package:eito_gestao_rural/dados/compras_extras.dart';
import 'package:flutter_test/flutter_test.dart';

// Textos reais extraídos pelo pdf.js (como no app) de uma GTA do SIDAGO e da
// nota do produtor (DANFE da Agrodefesa) de uma venda de 7 garrotes.
void main() {
  test('nota do produtor: número, total, cabeças, preço, emitente, destinatário e GTA', () {
    final n = lerNotaGado(File('test/arquivos/nf-venda-gado-pdfjs.txt').readAsStringSync());
    expect(n.numero, '028826477');
    expect(n.total, 36400);
    expect(n.cabecas, 7); // e não o CFOP 5101
    expect(n.precoUnitario, 5200);
    expect(n.data, '2026-12-18');
    expect(n.emitente, 'PRODUTORA DE EXEMPLO');
    expect(n.destinatario, 'VERA CRUZ AGRO PECUARIA LTDA');
    expect(n.gta, '506085');
  });

  test('GTA do SIDAGO: número, série, datas, finalidade, origem, destino e faixas', () {
    final t = File('test/arquivos/gta-sidago-pdfjs.txt').readAsStringSync();
    expect(pareceGta(t), isTrue);
    expect(pareceGta(File('test/arquivos/nf-venda-gado-pdfjs.txt').readAsStringSync()), isFalse);
    final g = lerGta(t);
    expect(g.numeroCompleto, 'AE 506085');
    expect(g.emissao, '2026-12-18');
    expect(g.validade, '2026-12-25');
    expect(g.finalidade, 'Recria');
    expect(g.origem, 'PRODUTORA DE EXEMPLO');
    expect(g.destino, 'VERA CRUZ AGROPECUARIA LTDA');
    expect(g.fazendaOrigem, 'FAZ. MONTE ALEGRE');
    expect(g.fazendaDestino, 'FAZENDA COVOA');
    expect(g.total, 7);
    expect(g.faixas, [0, 0, 7, 0, 0, 0, 0, 0]);
  });
}
