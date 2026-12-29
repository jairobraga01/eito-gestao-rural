// Passagem de serviço: o que está em andamento na fazenda, num texto para quem
// vai ficar no lugar (férias, folga, atestado).
import 'cadernos.dart';
import 'cria.dart' show vacasParaParir;
import 'db.dart';
import 'dia_a_dia.dart' show enjeitados, manutencoes, nomePiquete;
import 'enfermaria.dart';
import 'herbicida.dart';
import 'mapa.dart' show lotacaoPiquetes;
import 'ronda.dart' show estadoCerto, pontosDaRonda;
import 'tarefas.dart' show tarefas;
import 'tropa.dart' show avisosTropa;

String _t(Object? v) => v == null ? '' : '$v';
String _br(Object? v) => _t(v).length < 10 ? '' : '${_t(v).substring(8, 10)}/${_t(v).substring(5, 7)}';

/// Cada parte com as linhas dela; parte vazia não entra.
List<(String, List<String>)> partesPassagem(String hoje) {
  final lot = lotacaoPiquetes().values.where((l) => l.cabecas > 0).toList()..sort((a, b) => b.cabecas.compareTo(a.cabecas));
  String prazo(Object? p) => _br(p).isEmpty ? '' : ' (até ${_br(p)})';
  return [
    ('Onde está o gado', [for (final l in lot) '${l.piquete['nome']}: ${l.cabecas} cabeça${l.cabecas == 1 ? '' : 's'}']),
    ('Pasto fechado, não pôr gado', [for (final p in pastosFechados(hoje)) '${p.piquete['nome']}: herbicida, libera em ${_br(p.liberadoEm)}']),
    ('Em tratamento', [
      for (final t in tratamentos())
        '${t.animal['brinco']}${nomePiquete(t.animal['piquete_id']).isEmpty ? '' : ' (${nomePiquete(t.animal['piquete_id'])})'}: ${[_t(t.reg['produto']), _t(t.reg['dose'])].where((x) => x.isNotEmpty).join(', ')}, '
            '${t.dosesFeitas ? 'tomou tudo, ver se sarou' : 'dose ${t.aplicadas.length + 1} de ${t.total} em ${_br(t.proxima)}'}',
    ]),
    ('Vacas para parir em 30 dias', [
      for (final v in vacasParaParir(hoje, ate: 30))
        '${v.vaca['brinco']}${nomePiquete(v.vaca['piquete_id']).isEmpty ? '' : ' (${nomePiquete(v.vaca['piquete_id'])})'}: ${_br(v.previsto)}${v.novilha ? ', primeira cria' : ''}',
    ]),
    ('Bezerros enjeitados', [for (final a in enjeitados()) if (a['status'] == 'Ativo') '${a['brinco']}: ${[_t(a['criacao']).isEmpty ? 'criado à parte' : a['criacao'], if (_t(a['enjeitado_obs']).isNotEmpty) a['enjeitado_obs']].join(', ')}']),
    ('Água e cocho', [
      for (final p in pontosDaRonda(hoje))
        '${p.ponto['nome']}: olhar ${p.limite == 1 ? 'todo dia' : 'a cada ${p.limite} dias'}'
            '${p.ultima != null && p.ultima!['estado'] != estadoCerto ? ', ${_t(p.ultima!['estado']).toLowerCase()}${_t(p.ultima!['obs']).isEmpty ? '' : ' (${p.ultima!['obs']})'}' : ''}',
    ]),
    ('Tarefas', [for (final t in tarefas(feitas: false)) '${_t(t['titulo'])}${prazo(t['prazo'])}']),
    ('Consertos', [for (final m in manutencoes(feitas: false)) '${m['item']}${_t(m['descricao']).isEmpty ? '' : ': ${m['descricao']}'}${prazo(m['prazo'])}']),
    ('Cavalos e burros', [for (final (c, x) in avisosTropa(hoje, dias: 30)) '${c['nome']}: ${x['cuidado']} em ${_br(x['proxima'])}']),
    ('Ferramentas emprestadas', [for (final f in ferramentas()) '${f['item']}: com ${f['com']}']),
    ('Trazer da cidade', [for (final c in listaCidade()) '${c['item']}${_t(c['qtd']).isEmpty ? '' : ': ${c['qtd']}'}']),
  ].where((p) => p.$2.isNotEmpty).toList();
}

String textoPassagem(String hoje, {String de = '', String para = '', String recado = '', Set<String> fora = const {}}) => [
      '*Passagem de serviço · ${_t(Db.registro('propriedades', Db.pid)?['nome'])}*',
      if (de.isNotEmpty || para.isNotEmpty) [if (de.isNotEmpty) 'Sai: $de', if (para.isNotEmpty) 'Fica: $para'].join(' · '),
      if (recado.isNotEmpty) '\n$recado',
      for (final (titulo, l) in partesPassagem(hoje))
        if (!fora.contains(titulo)) ...['\n*$titulo*', for (final x in l) '• $x'],
    ].join('\n');
