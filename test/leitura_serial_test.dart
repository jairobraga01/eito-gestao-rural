import 'package:eito_gestao_rural/dados/aparelhos.dart';
import 'package:eito_gestao_rural/dispositivos/conexao_ble.dart';
import 'package:eito_gestao_rural/dispositivos/leitor_teclado.dart';
import 'package:eito_gestao_rural/dispositivos/leitura_serial.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('brinco eletrônico com espaço, traço ou prefixo', () {
    final l = LeituraSerial();
    expect(l.receber('982 000412345678'), '982000412345678');
    expect(l.receber('LA 982-000412345679\r'), '982000412345679');
    expect(l.receber(''), isNull);
  });

  test('peso só entra quando estabiliza e não repete', () {
    final l = LeituraSerial();
    expect(l.receber('US,GS,+00448.0kg'), isNull);
    expect(l.receber('ST,GS,+00450.0kg'), isNull);
    expect(l.receber('ST,GS,+00450.0kg'), '450');
    expect(l.receber('ST,GS,+00450.0kg'), isNull);
    // Balança vazia e outro animal com o mesmo peso: entrega de novo.
    expect(l.receber('ST,GS,+00000.0kg'), isNull);
    expect(l.receber('  450 kg'), isNull);
    expect(l.receber('  450 kg'), isNull);
    expect(l.receber('  450 kg'), '450');
    expect(l.receber('w0451.5'), isNull);
    expect(l.receber('w0451.5'), isNull);
    expect(l.receber('w0451.5'), '451.5');
  });

  test('indicador que manda brinco e peso na mesma linha', () {
    final l = LeituraSerial();
    expect(l.receberTodas('982000412345678,450.5'), ['982000412345678', '450.5']);
    expect(l.receberTodas('LA 982 000412345679;452 kg'), ['982000412345679', '452']);
    // Data e hora junto com o brinco não viram peso.
    expect(l.receberTodas('982000412345680,06/12/2026,14:22'), ['982000412345680']);
    // Linha só de peso com vírgulas continua esperando estabilizar.
    expect(l.receberTodas('ST,GS,+00450.0kg'), isEmpty);
    expect(l.receberTodas('ST,GS,+00450.0kg'), ['450']);
    expect(l.receberTodas('   '), isEmpty);
  });

  test('conexão entrega ao app e guarda as linhas cruas', () {
    final recebidas = <String>[];
    final cancelar = LeitorTeclado.instancia.assinar(recebidas.add);
    final c = ConexaoBle.instancia;
    c.receberLinha('982000412345678,450.5');
    expect(recebidas, ['982000412345678', '450.5']);
    expect(c.linhasCruas.first, '982000412345678,450.5');
    for (var i = 0; i < 60; i++) {
      c.receberLinha('linha $i');
    }
    expect(c.linhasCruas.length, 40);
    expect(c.linhasCruas.first, 'linha 59');
    cancelar();
  });

  test('ordem das conexões por marca e no iPhone', () {
    expect(ordemDeConexoes(aparelhoPorId('allflex'), iphone: false).first, Conexao.serial);
    expect(ordemDeConexoes(aparelhoPorId('datamars'), iphone: false).first, Conexao.direta);
    expect(ordemDeConexoes(aparelhoPorId('nacional'), iphone: true), [Conexao.teclado]);
    expect(ordemDeConexoes(null, iphone: false), Conexao.values);
    for (final a in aparelhos) {
      expect(a.conexoes.toSet().length, 3, reason: a.id);
    }
  });

  test('texto do teste para o suporte', () {
    final t = textoTesteSuporte(
      aparelho: aparelhoPorId('nacional'),
      conexao: 'Porta serial, 9600 baud',
      plataforma: 'Android',
      linhasCruas: ['\x02ST,GS,+00450.0kg'],
      leituras: ['450'],
    );
    expect(t, contains('Indicadores nacionais'));
    expect(t, contains('Porta serial, 9600 baud'));
    expect(t, contains('·ST,GS,+00450.0kg'));
    expect(t, contains('Leituras entendidas pelo Eito: 450'));
    expect(textoTesteSuporte(plataforma: 'iPhone/iPad', linhasCruas: [], leituras: []), contains('nada chegou'));
  });
}
