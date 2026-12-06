# Painel 2.0 — Gestão para o Aviário Bom Jesus

[![CI](https://github.com/oficialfh/Painel-2.0/actions/workflows/ci.yml/badge.svg)](https://github.com/oficialfh/Painel-2.0/actions/workflows/ci.yml)
[![Deploy Web](https://github.com/oficialfh/Painel-2.0/actions/workflows/deploy-web.yml/badge.svg)](https://github.com/oficialfh/Painel-2.0/actions/workflows/deploy-web.yml)
[![Monitoramento](https://github.com/oficialfh/Painel-2.0/actions/workflows/monitoramento.yml/badge.svg)](https://github.com/oficialfh/Painel-2.0/actions/workflows/monitoramento.yml)

**Acesse:** https://oficialfh.github.io/Painel-2.0/ · **APK Android:** [Releases](https://github.com/oficialfh/Painel-2.0/releases)

> Evolução do projeto acadêmico **[atv1](https://github.com/oficialfh/atv1)** (MVP entregue na disciplina de Projeto de Software). O histórico completo de commits foi preservado; a partir da versão 2.0 o desenvolvimento continua neste repositório.

Aplicativo mobile de gestão de **vendas, caixa e estoque** para o **Aviário Bom Jesus**, pequeno comércio familiar de Curitiba/PR.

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
| Clientes | Cadastro (nome e telefone opcional) e histórico de compras *(rodada 1)* |
| Financeiro | Dashboard: faturamento, lucro, margem, ticket médio, saídas, vendas por dia, pagamentos e mais vendidos *(rodada 1)* |

**Diferencial:** funciona 100% offline, no celular do balcão, com botões grandes, alto contraste e alertas por texto, ícone e cor.

## Validação com a comunidade

| Rodada | Data | Participantes | Ajustes gerados |
|---|---|---|---|
| 1 | 05/12/2026 | Anderson (proprietário) e Kleber (colaborador) | Nova Venda só com os itens escolhidos (PR #5), cadastro de clientes (PR #6) e dashboard Financeiro (PR #7) |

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
  models/        # Produto, Venda, ItemVenda, MovimentoCaixa, Cliente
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

## Publicação e monitoramento

- **Web:** build Flutter Web publicado no GitHub Pages a cada merge na `main` (`deploy-web.yml`). O SQLite roda em WebAssembly e os dados ficam no navegador.
- **Android:** cada tag `v*` gera uma Release com o APK (`release.yml`).
- **Monitoramento:** `monitoramento.yml` verifica a cada 30 min a página, o `health.json` (versão e commit publicados), o `sqlite3.wasm` e o `main.dart.js`. Se algo falhar, abre automaticamente uma issue `downtime`; quando volta, fecha a issue.

## Fluxo de trabalho

- Branch principal: `main`
- Cada funcionalidade em uma branch `feat/...`, integrada via **Pull Request** com auto-revisão
- Commits semânticos: `feat:`, `fix:`, `test:`, `ci:`, `docs:`, `refactor:`

---
Parceiro: Aviário Bom Jesus · Curitiba/PR
