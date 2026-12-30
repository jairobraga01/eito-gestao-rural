import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/proteinado.dart';

/// Fórmula de baixo consumo usada nos testes: batida de 400 kg, 450 g por dia.
Future<Reg> formulaExemplo() async {
  int id(String nome) => insumos().firstWhere((i) => i['nome'] == nome)['id'] as int;
  final f = {
    'propriedade_id': Db.pid,
    'nome': 'Fortaleza',
    'tipo': 'Baixo consumo',
    'itens': [
      for (final (n, kg) in [('Núcleo', 40), ('Sal branco', 120), ('Farelo de soja', 80), ('Milho', 140), ('Ureia', 20)])
        {'insumo_id': id(n), 'kg': kg},
    ],
    'saco_qtd': 0,
    'saco_preco': 0,
    'mao_obra': 0,
    'consumo_g': 450,
    'cabecas': 1,
    'meses': 4,
  };
  return Db.registro('formulas', await Db.inserir('formulas', f))!;
}
