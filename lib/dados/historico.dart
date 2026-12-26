// Registro de quem lançou o quê: cada gravação leva criado_por/criado_nome/
// criado_em (ou alterado_*) — veja Db._carimbar.
import 'db.dart';

const nomesTabela = {
  'propriedades': 'Propriedade',
  'lotes': 'Lote',
  'piquetes': 'Piquete/Pasto',
  'pastagens': 'Pastagem',
  'pontos': 'Ponto do mapa',
  'ocorrencias': 'Ocorrência',
  'contagens': 'Contagem',
  'saidas': 'Saída',
  'entradas': 'Entrada',
  'semens': 'Sêmen',
  'protocolos': 'Protocolo',
  'estacoes': 'Estação de monta',
  'custos': 'Custo',
  'chuvas': 'Chuva',
  'insumos': 'Insumo',
  'formulas': 'Fórmula',
  'dividas': 'Dívida',
  'contas': 'Conta',
  'cotacoes': 'Cotação',
  'estoque': 'Estoque',
  'dietas': 'Dieta',
  'confinamentos': 'Ciclo de confinamento',
  'cocho': 'Leitura de cocho',
  'tarefas': 'Tarefa',
  'animais': 'Animal',
  'reproducoes': 'Reprodução',
  'sanidade': 'Sanidade',
  'pesagens': 'Pesagem',
  'escores': 'Escore (ECC)',
  'ordenhas': 'Ordenha',
  'precos_insumo': 'Preço de insumo',
  'batidas': 'Batida',
  'contatos': 'Contato',
  'abates': 'Romaneio do frigorífico',
  'maquinas': 'Máquina',
  'manutencoes': 'Manutenção',
  'funcionarios': 'Funcionário ou prestador',
  'pagamentos_func': 'Pagamento de funcionário ou prestador',
  'volumosos': 'Volumoso',
  'contratos': 'Contrato',
  'escalas': 'Escala do frigorífico',
  'travas': 'Trava de preço',
  'pesagens_avulsas': 'Pesagem avulsa',
  'exames_androl': 'Exame andrológico',
  'diario': 'Caderno, recado ou ponto',
  'seguros': 'Seguro',
  'config': 'Ajuste',
  'config_fin': 'Ajuste do financeiro',
};

class Lancamento {
  const Lancamento({
    required this.tabela,
    required this.registro,
    required this.quando,
    required this.quem,
    required this.quemUid,
    required this.alterou,
  });

  /// Lê do próprio registro quem lançou (ou alterou) e quando.
  factory Lancamento.de(String tabela, Reg r) {
    final alterou = r['alterado_em'] != null;
    final p = alterou ? 'alterado' : 'criado';
    return Lancamento(
      tabela: tabela,
      registro: r,
      quando: '${r['${p}_em'] ?? ''}',
      quem: '${r['${p}_nome'] ?? ''}',
      quemUid: '${r['${p}_por'] ?? ''}',
      alterou: alterou,
    );
  }

  final String tabela;
  final Reg registro;
  final String quando;
  final String quem;
  final String quemUid;
  final bool alterou;

  String get oQue => nomesTabela[tabela] ?? tabela;

  /// Brinco, nome ou título que identifica o registro.
  String get detalhe {
    final r = registro;
    final animal = r['animal_id'] ?? r['femea_id'];
    if (animal != null) {
      final a = Db.registro('animais', animal);
      if (a != null) return 'Brinco ${a['brinco'] ?? '-'}';
    }
    for (final c in ['brinco', 'nome', 'titulo', 'descricao', 'tipo', 'produto']) {
      final v = r[c];
      if (v != null && '$v'.trim().isNotEmpty) return c == 'brinco' ? 'Brinco $v' : '$v';
    }
    return '';
  }
}

/// Lançamentos mais recentes da propriedade aberta, de todos ou de [uid].
List<Lancamento> lancamentos({String? uid, int limite = 300}) {
  final pid = Db.pid;
  final daProp = <int>{
    for (final a in Db.registros('animais'))
      if (a['propriedade_id'] == pid) a['id'] as int,
  };
  final lista = <Lancamento>[];
  // Todas as tabelas que a equipe grava (menos os ajustes).
  for (final t in Db.tabelas.where((t) => t != 'config' && t != 'config_fin')) {
    for (final r in Db.registros(t)) {
      final prop = r['propriedade_id'];
      final animal = r['animal_id'] ?? r['femea_id'];
      if (t == 'propriedades') {
        if (r['id'] != pid) continue;
      } else if (prop != null) {
        if (prop != pid) continue;
      } else if (animal != null) {
        if (!daProp.contains(animal)) continue;
      } else if (r['piquete_id'] != null) {
        // Pastagens só guardam o piquete: a fazenda vem dele.
        if (Db.registro('piquetes', r['piquete_id'])?['propriedade_id'] != pid) continue;
      }
      final l = Lancamento.de(t, r);
      if (l.quando.isEmpty || (uid != null && l.quemUid != uid)) continue;
      lista.add(l);
    }
  }
  lista.sort((a, b) => b.quando.compareTo(a.quando));
  return lista.take(limite).toList();
}
