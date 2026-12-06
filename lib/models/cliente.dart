/// Cliente do aviário (pedido do proprietário na rodada 1).
/// Minimização de dados (LGPD): apenas nome e, opcionalmente, telefone,
/// coletado com autorização do cliente. Sem CPF ou endereço.
class Cliente {
  final int? id;
  final String nome;
  final String? telefone;
  final String? observacao;
  final bool ativo;
  final DateTime criadoEm;

  const Cliente({
    this.id,
    required this.nome,
    this.telefone,
    this.observacao,
    this.ativo = true,
    required this.criadoEm,
  });

  Cliente copyWith({
    int? id,
    String? nome,
    String? telefone,
    String? observacao,
    bool? ativo,
  }) =>
      Cliente(
        id: id ?? this.id,
        nome: nome ?? this.nome,
        telefone: telefone ?? this.telefone,
        observacao: observacao ?? this.observacao,
        ativo: ativo ?? this.ativo,
        criadoEm: criadoEm,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id_cliente': id,
        'nome': nome,
        'telefone': (telefone == null || telefone!.trim().isEmpty) ? null : telefone,
        'observacao':
            (observacao == null || observacao!.trim().isEmpty) ? null : observacao,
        'ativo': ativo ? 1 : 0,
        'criado_em': criadoEm.toIso8601String(),
      };

  factory Cliente.fromMap(Map<String, Object?> m) => Cliente(
        id: m['id_cliente'] as int?,
        nome: m['nome'] as String,
        telefone: m['telefone'] as String?,
        observacao: m['observacao'] as String?,
        ativo: (m['ativo'] as int) == 1,
        criadoEm: DateTime.parse(m['criado_em'] as String),
      );
}

/// Resumo de compras do cliente (histórico).
class ResumoCliente {
  final int compras;
  final int totalGasto; // centavos
  final DateTime? ultimaCompra;
  const ResumoCliente(this.compras, this.totalGasto, this.ultimaCompra);

  int get ticketMedio => compras == 0 ? 0 : (totalGasto / compras).round();
}
