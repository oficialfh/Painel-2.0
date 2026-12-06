## Painel 2.0 — Aviário Bom Jesus

Base: atv1 1.0.0 (versão final do MVP acadêmico).

App de gestão de **vendas, caixa e estoque** do **Aviário Bom Jesus** (Curitiba/PR), alinhado ao **ODS 8 (meta 8.3)**.

### Acesso
- **Web (nuvem):** https://oficialfh.github.io/Painel-2.0/
- **Android:** baixe o arquivo `.apk` abaixo e instale (permita "fontes desconhecidas")

### Funcionalidades
- Acesso protegido por senha (hash Argon2id, bloqueio após 5 tentativas)
- Cadastro de produtos com estoque mínimo e validade
- Nova Venda só com os itens escolhidos, total automático e baixa de estoque
- Caixa do dia com entradas automáticas e saídas manuais
- Alertas de estoque baixo e de validade (texto + ícone + cor)
- Clientes com histórico de compras *(rodada 1 de validação)*
- Dashboard Financeiro por período *(rodada 1 de validação)*

### Qualidade
48 testes automatizados · cobertura ~87% · CI no GitHub Actions · monitoramento de disponibilidade a cada 30 min
