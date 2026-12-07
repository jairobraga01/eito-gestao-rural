import 'package:eito_gestao_rural/dados/clima.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/mapa.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int pid;

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    pid = Db.pid;
  });

  tearDown(Db.encerrar);

  test('lê coordenadas coladas do Google Maps', () {
    expect(lerCoordenadas('-15.312345, -49.123456'), (-15.312345, -49.123456));
    expect(lerCoordenadas('-15,312345, -49,123456'), (-15.312345, -49.123456));
    expect(lerCoordenadas('-15.31,-49.12'), (-15.31, -49.12));
    expect(lerCoordenadas('-15,31'), (-15.31, null));
    expect(lerCoordenadas(''), (null, null));
    expect(coordenadaValida(-15.3, -49.1), isTrue);
    expect(coordenadaValida(-95, -49.1), isFalse);
    expect(coordenadaValida(0, 0), isFalse);
  });

  test('a sede do cadastro vem antes do Mapa e da localização antiga', () async {
    expect(localDaFazenda(pid), isNull);
    await Db.inserir('piquetes', {
      'propriedade_id': pid,
      'nome': 'P1',
      'contorno': contornoParaSalvar([(lat: -15.30, lng: -49.10), (lat: -15.30, lng: -49.08), (lat: -15.28, lng: -49.09)]),
    });
    expect(origemDoLocal(pid), 'Centro dos piquetes do Mapa');
    await Db.inserir('pontos', {'propriedade_id': pid, 'nome': 'Casa', 'tipo': 'Sede', 'lat': -15.25, 'lng': -49.05});
    expect(localDaFazenda(pid), (lat: -15.25, lng: -49.05));
    await Db.salvarConfig('clima', {'$pid': {'lat': -15.2, 'lng': -49.0}});
    expect(localDaFazenda(pid), (lat: -15.2, lng: -49.0));
    await Db.salvarPropriedade({'sede_lat': -15.312345, 'sede_lng': -49.123456}, id: pid);
    expect(localDaFazenda(pid), (lat: -15.312345, lng: -49.123456));
    expect(origemDoLocal(pid), 'Sede (cadastro da propriedade)');
    // "Mudar" na tela de clima grava no cadastro da sede.
    await salvarLocal(pid, (lat: -15.4, lng: -49.2));
    expect(Db.registro('propriedades', pid)?['sede_lat'], -15.4);
    expect(localDaFazenda(pid), (lat: -15.4, lng: -49.2));
  });
}
