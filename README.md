# atv1 — Gestão para o Aviário Bom Jesus

Aplicativo mobile (MVP) de gestão de **vendas, caixa e estoque** para o **Aviário Bom Jesus**, pequeno comércio familiar de Curitiba/PR.

Projeto desenvolvido na disciplina de **Projeto de Software** (Análise e Desenvolvimento de Sistemas), alinhado ao **ODS 8 — Trabalho Decente e Crescimento Econômico (meta 8.3)**.

## Problema

O aviário não possui sistema de gestão: caixa, vendas e estoque são controlados manualmente. Isso gera falta de produtos, perda de itens vencidos e desconhecimento do lucro real.

## Solução (MVP)

| Módulo | O que faz |
|---|---|
| Acesso | Senha do proprietário (hash Argon2id, sem texto limpo) |
| Vendas | Registro rápido de vendas com total automático |
| Estoque | Baixa automática, alerta de estoque mínimo e de validade (≤ 30 dias) |
| Caixa | Entrada automática por venda, saídas manuais e saldo do dia |
| Relatórios | Faturamento, lucro e produtos mais vendidos *(desejável)* |

**Diferencial:** funciona 100% offline, no celular do balcão, com botões grandes, alto contraste e alertas por texto, ícone e cor.

## Tecnologias

- **Flutter 3.x / Dart 3.x** — app Android/iOS com um único código
- **Arquitetura:** monolítica em camadas — MVVM + Repository
- **Banco:** SQLite local (`sqflite`)
- **Estado:** `provider`
- **Testes:** `flutter_test` (unitários e de integração)
- **CI:** GitHub Actions (análise, testes e build do APK)

## Estrutura

```
lib/
  models/        # Produto, Venda, ItemVenda, MovimentoCaixa
  data/          # banco SQLite e repositórios
  viewmodels/    # regras de negócio
  views/         # telas Flutter
test/            # testes unitários e de integração
```

## Como executar

```bash
flutter pub get
flutter test
flutter run
```

## Fluxo de trabalho

- Branch principal: `main`
- Cada funcionalidade em uma branch `feat/...`, integrada via **Pull Request** com auto-revisão
- Commits semânticos: `feat:`, `fix:`, `test:`, `ci:`, `docs:`, `refactor:`

---
Parceiro: Aviário Bom Jesus · Curitiba/PR
