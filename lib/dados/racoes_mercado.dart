// Tipos de ração e suplemento vendidos no mercado, por fase do gado: proteína,
// energia e quanto dar.
//
// Faixas de: Embrapa Gado de Corte (suplementação na ILPF), SENAR/Embrapa
// (aulas 12 e 14 de nutrição), Embrapa Gado de Leite (500 perguntas; cria e
// recria de bezerras) e rótulos de fábricas de ração, consultados em 12/2026.
import 'formular_racao.dart' show TipoRacao;

/// Como se mede a quantidade: % do peso, quilos por dia ou litros de leite por quilo.
enum MedidaRacao { peso, quilos, litros }

class RacaoMercado {
  const RacaoMercado(this.nome, this.quando,
      {required this.pb,
      this.pbRotulo = '',
      this.ndt = 0,
      this.medida = MedidaRacao.peso,
      required this.quanto,
      required this.de,
      required this.ate,
      required this.animal,
      this.ganho = '',
      this.sal = 0,
      required this.nucleo,
      this.ureiaMax = 0,
      this.jovem = false,
      this.preParto = false});

  final String nome, quando;

  /// Proteína bruta da ração pronta (%) e a faixa que se acha à venda.
  final double pb;
  final String pbRotulo;

  /// NDT mínimo (% da matéria seca); 0 quando o rótulo não fala.
  final double ndt;

  final MedidaRacao medida;

  /// Quantidade usual e a faixa, em [medida].
  final double quanto, de, ate;

  /// Peso do animal para começar a conta (kg).
  final double animal;
  final String ganho;

  /// Sal branco para segurar o consumo e núcleo, em % da ração.
  final double sal, nucleo;

  /// Teto da ureia, em % da ração.
  final double ureiaMax;

  /// Bezerro novo: sem ureia nem algodão.
  final bool jovem;

  /// Pré-parto: nada de cálcio a mais.
  final bool preParto;

  /// Quilos por cabeça por dia.
  double kgDia({required double peso, required double quanto, double litros = 0}) => switch (medida) {
        MedidaRacao.peso => peso * quanto / 100,
        MedidaRacao.quilos => quanto,
        MedidaRacao.litros => quanto <= 0 ? 0 : litros / quanto,
      };
}

const _proteinadoSeca = RacaoMercado('Proteinado da seca', 'Pasto seco, para não perder peso',
    pb: 40, pbRotulo: '30 a 45%', quanto: 0.15, de: 0.1, ate: 0.2, animal: 300, ganho: '200 a 400 g por dia', sal: 17, nucleo: 20, ureiaMax: 12);
const _proteinadoAguas = RacaoMercado('Proteinado das águas', 'Pasto verde, para ganhar um pouco mais',
    pb: 25, pbRotulo: '20 a 25%', quanto: 0.15, de: 0.1, ate: 0.2, animal: 300, sal: 20, nucleo: 20, ureiaMax: 4);
const _energeticoSeca = RacaoMercado('Proteico-energético da seca', 'Pasto seco, com mais ganho',
    pb: 30, pbRotulo: '25 a 30%', quanto: 0.3, de: 0.2, ate: 0.5, animal: 300, sal: 15, nucleo: 10, ureiaMax: 4);
const _energeticoAguas = RacaoMercado('Proteico-energético das águas', 'Pasto verde, com mais ganho',
    pb: 20, pbRotulo: '15 a 20%', quanto: 0.3, de: 0.2, ate: 0.7, animal: 300, sal: 15, nucleo: 10, ureiaMax: 3);

/// As rações de cada atalho, da mais leve para a mais forte.
const racoesMercado = <TipoRacao, List<RacaoMercado>>{
  TipoRacao.corte: [
    _proteinadoSeca,
    _proteinadoAguas,
    _energeticoSeca,
    _energeticoAguas,
    RacaoMercado('Semiconfinamento', 'Engorda no pasto com ração todo dia',
        pb: 16, pbRotulo: '15 a 20%', ndt: 70, quanto: 1, de: 0.8, ate: 1.2, animal: 400, ganho: '700 g a 1 kg por dia', nucleo: 3, ureiaMax: 1.5),
    RacaoMercado('Terminação intensiva a pasto (TIP)', 'Acabamento de carcaça no pasto',
        pb: 16, pbRotulo: '15 a 18%', ndt: 72, quanto: 2, de: 1.5, ate: 2, animal: 430, ganho: 'acima de 1,2 kg por dia', nucleo: 3, ureiaMax: 1),
  ],
  TipoRacao.recria: [
    RacaoMercado('Pós-desmama', 'Bezerro desmamado, primeiros meses',
        pb: 18, pbRotulo: '16 a 18%', ndt: 75, quanto: 1, de: 0.5, ate: 1.2, animal: 190, nucleo: 4, jovem: true),
    _proteinadoSeca,
    _proteinadoAguas,
    _energeticoSeca,
    _energeticoAguas,
    RacaoMercado('Recria intensiva a pasto (RIP)', 'Garrote ganhando muito antes da engorda',
        pb: 20, pbRotulo: '20 a 25%', ndt: 70, quanto: 1, de: 0.7, ate: 1.2, animal: 280, ganho: '700 g a 1 kg por dia', nucleo: 3, ureiaMax: 1.5),
  ],
  TipoRacao.leite: [
    RacaoMercado('Lactação 18%', 'Vaca em leite no pasto verde',
        pb: 18, pbRotulo: '16 a 18%', ndt: 75, medida: MedidaRacao.litros, quanto: 3, de: 2.5, ate: 4, animal: 450, nucleo: 3, ureiaMax: 2),
    RacaoMercado('Lactação 22%', 'Vaca em leite na silagem ou no pasto seco',
        pb: 22, pbRotulo: '20 a 22%', ndt: 75, medida: MedidaRacao.litros, quanto: 3, de: 2.5, ate: 4, animal: 450, nucleo: 3, ureiaMax: 2),
    RacaoMercado('Lactação 24%', 'Vaca de alta produção na silagem',
        pb: 24, pbRotulo: '24 a 28%', ndt: 75, medida: MedidaRacao.litros, quanto: 2.5, de: 2, ate: 3, animal: 550, nucleo: 3, ureiaMax: 1),
    RacaoMercado('Pré-parto', 'Últimos 21 a 30 dias antes do parto',
        pb: 20, pbRotulo: '18 a 27%', ndt: 75, quanto: 0.7, de: 0.5, ate: 1, animal: 500, nucleo: 3, preParto: true),
    RacaoMercado('Vaca seca magra', 'Reforço a partir de 90 dias antes do parto',
        pb: 20, pbRotulo: '20%', ndt: 70, medida: MedidaRacao.quilos, quanto: 2, de: 2, ate: 3, animal: 450, nucleo: 3, ureiaMax: 1),
    RacaoMercado('Bezerra mamando', 'Ração inicial: da segunda semana até a desmama',
        pb: 18, pbRotulo: '16 a 22%', ndt: 80, medida: MedidaRacao.quilos, quanto: 0.8, de: 0.1, ate: 1, animal: 60, nucleo: 3, jovem: true),
    RacaoMercado('Bezerra desmamada e novilha', 'Da desmama até emprenhar',
        pb: 18, pbRotulo: '16 a 19%', ndt: 75, medida: MedidaRacao.quilos, quanto: 2, de: 1, ate: 2, animal: 150, nucleo: 3, jovem: true),
  ],
  TipoRacao.creep: [
    RacaoMercado('Creep 18%', 'O mais usado: bezerro pesado na desmama',
        pb: 18, pbRotulo: '16 a 20%', ndt: 75, quanto: 0.5, de: 0.4, ate: 1, animal: 120, nucleo: 10, jovem: true),
    RacaoMercado('Creep de baixo consumo', 'Suplemento com sal, para gastar pouco',
        pb: 20, pbRotulo: '20%', quanto: 0.2, de: 0.2, ate: 0.4, animal: 120, sal: 10, nucleo: 10, jovem: true),
  ],
};
