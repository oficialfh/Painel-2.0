/// Listas fechadas do domínio, espelhando a planilha CAIXA_2 do aviário.
/// Cada mapa liga a chave gravada no banco ao rótulo mostrado na tela.
library;

/// Forma de venda do produto (coluna TIPO da planilha).
const Map<String, String> formasVenda = {
  'granel': 'A granel / kg',
  'und_pct': 'Pct',
  'fardo': 'Fardo',
  'diversos': 'Mercadorias diversas',
};

/// Formas de pagamento das ENTRADAS (coluna PAGAMENTO).
const Map<String, String> formasPagamentoVenda = {
  'dinheiro': 'Dinheiro',
  'pix': 'Pix',
  'debito': 'Cartão débito',
  'credito': 'Cartão crédito',
  'credito_parcelado': 'Crédito parcelado',
  'ag_pagamento': 'Ag. pagamento',
  'misto': 'Pagamento misto',
  'nao_informado': 'Não informado',
};

/// Formas usadas em um pagamento misto (cada parte).
const List<String> formasParteMisto = ['dinheiro', 'pix', 'debito', 'credito'];

/// Status do pagamento (coluna STATUS).
const Map<String, String> statusPagamento = {
  'finalizado': 'Finalizado',
  'aguardando': 'Aguardando pagamento',
  'em_debito': 'Em débito',
};

/// Destino das SAÍDAS (coluna DESTINO).
const Map<String, String> destinosSaida = {
  'fornecedor': 'Fornecedor',
  'desp_loja': 'Desp. loja',
  'dp_rh': 'DP & RH',
  'mei_impostos': 'MEI & impostos',
  'manutencao': 'Manutenção',
  'investimentos': 'Investimentos',
  'pro_labore': 'Pró-labore',
  'caixa_estoque': 'Caixa / Estoque',
};

/// Outros destinos internos (gerados pelo sistema).
const Map<String, String> destinosInternos = {
  'venda': 'Venda',
  'recebimento': 'Recebimento de conta',
  'sangria': 'Sangria',
  'suprimento': 'Suprimento',
  'estorno': 'Estorno',
  'outros': 'Outros',
};

/// Formas de pagamento das SAÍDAS (coluna FORMA DE PGT).
const Map<String, String> formasPagamentoSaida = {
  'dinheiro': 'Dinheiro',
  'pix': 'Pix',
  'debito': 'Cartão débito',
  'credito': 'Cartão crédito',
  'credito_parcelado': 'Crédito parcelado',
  'boleto': 'Boleto',
  'cheque': 'Cheque',
  'boleto_parcelado': 'Boleto parcelado',
  'caixa_estoque': 'Caixa / Estoque',
  'nao_informado': 'Não informado',
};

/// Espécies atendidas.
const Map<String, String> especies = {
  'caes': 'Cães',
  'gatos': 'Gatos',
  'passaros': 'Pássaros',
  'outros': 'Outros',
};

/// Categorias de produto (chaves compatíveis com a versão 1.0).
const Map<String, String> categorias = {
  'racao': 'Ração',
  'semente': 'Sementes e misturas',
  'acessorio': 'Acessórios',
  'gaiola': 'Gaiolas',
  'veterinario': 'Veterinário',
  'outros': 'Outros (bebidas, doces, higiene...)',
};

/// Departamentos (segmentação pedida pelo cliente em 06/12/2026): é o
/// primeiro nível do produto, usado nos filtros do caixa e das listas.
/// Departamento → categoria → subcategoria.
const Map<String, String> departamentos = {
  'racao_caes': 'Ração cachorro',
  'racao_gatos': 'Ração de gato',
  'racao_passaros': 'Ração de pássaros',
  'a_granel': 'A granel',
  'sementes': 'Sementes e misturas',
  'doces': 'Doces',
  'refri': 'Refri e bebidas',
  'brinde': 'Brinde',
  'acessorios': 'Acessórios',
  'higiene': 'Higiene e limpeza',
  'farmacia': 'Farmácia veterinária',
  'gaiolas': 'Gaiolas e viveiros',
  'outros': 'Outros',
};

/// Departamento sugerido quando o produto ainda não tem um escolhido.
String departamentoSugerido({required String categoria, String? especie, required String formaVenda, String? subcategoria}) {
  final sub = (subcategoria ?? '').toLowerCase();
  if (sub.contains('bebida') || sub.contains('refri')) return 'refri';
  if (sub.contains('doce') || sub.contains('snack')) return 'doces';
  if (sub.contains('higien') || sub.contains('areia') || sub.contains('tapete')) return 'higiene';
  if (sub.contains('brinde')) return 'brinde';
  if (formaVenda == 'granel') return 'a_granel';
  switch (categoria) {
    case 'racao':
      return switch (especie) { 'caes' => 'racao_caes', 'gatos' => 'racao_gatos', 'passaros' => 'racao_passaros', _ => 'outros' };
    case 'semente':
      return 'sementes';
    case 'acessorio':
      return 'acessorios';
    case 'gaiola':
      return 'gaiolas';
    case 'veterinario':
      return 'farmacia';
  }
  return 'outros';
}

/// Opções de condição de pagamento combinada com o fornecedor.
const List<String> condicoesFornecedor = [
  'Dinheiro', 'Pix', 'Débito', 'Crédito', 'Crédito parcelado', 'Boleto', 'Boleto parcelado', 'Cheque', 'Ag. pagamento', 'Consignado',
];

/// Tipos de movimentação de estoque.
const Map<String, String> tiposMovimentoEstoque = {
  'inicial': 'Saldo inicial',
  'venda': 'Venda',
  'compra': 'Entrada de mercadoria',
  'ajuste': 'Ajuste',
  'perda': 'Perda / avaria',
  'vencido': 'Vencido',
  'retirada': 'Retirada (consumo próprio)',
  'cancelamento': 'Cancelamento de venda',
};

/// Módulos do sistema (para permissões e menu).
const Map<String, String> modulos = {
  'dashboard': 'Dashboard',
  'caixa': 'Caixa',
  'financeiro': 'Financeiro',
  'estoque': 'Estoque',
  'produtos': 'Cadastrar produtos',
  'clientes': 'Clientes',
  'fornecedores': 'Fornecedores',
  'contas': 'Contas a pagar e a receber',
  'analise': 'Análise da loja',
};

/// Níveis de permissão.
const int semAcesso = 0;
const int visualizar = 1;
const int editar = 2;

const Map<int, String> niveisPermissao = {
  semAcesso: 'Sem acesso',
  visualizar: 'Só visualiza',
  editar: 'Vê e edita',
};

String rotulo(Map<String, String> mapa, String? chave) =>
    chave == null ? '—' : (mapa[chave] ?? chave);
