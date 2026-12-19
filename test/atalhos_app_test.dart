import 'dart:convert';
import 'dart:io';

import 'package:eito_gestao_rural/telas/atalhos_app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('atalho do ícone vem do endereço de abertura', () {
    expect(atalhoDaUrl(Uri.parse('https://eitogestao.com.br/?atalho=curral')), 'curral');
    expect(atalhoDaUrl(Uri.parse('https://eitogestao.com.br/?atalho=fila')), 'fila');
    expect(atalhoDaUrl(Uri.parse('https://eitogestao.com.br/')), isNull);
    expect(atalhoDaUrl(Uri.parse('https://eitogestao.com.br/?atalho=outra')), isNull);
  });

  test('manifest tem os mesmos atalhos do app, cada um com ícone', () {
    final m = jsonDecode(File('web/manifest.json').readAsStringSync()) as Map<String, dynamic>;
    final atalhos = (m['shortcuts'] as List).cast<Map<String, dynamic>>();
    expect([for (final a in atalhos) atalhoDaUrl(Uri.parse('https://x/${a['url']}'))], atalhosDoIcone);
    for (final a in atalhos) {
      for (final i in (a['icons'] as List).cast<Map<String, dynamic>>()) {
        expect(File('web/${i['src']}').existsSync(), isTrue, reason: i['src'] as String);
      }
    }
  });
}
