import 'package:atv1/data/repositorios.dart';
import 'package:atv1/models/enums.dart';
import 'package:atv1/models/modelos.dart';
import 'package:atv1/services/auth_service.dart';
import 'package:atv1/services/sessao.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

/// Melhorias pedidas pelo cliente (documento MELHORIAS DO APP, 06/12/2026).
void main() {
  test('departamento, fornecedor da ração/marca e reajuste por produto ou marca', () async {
    final loja = await lojaTeste();
    final f = await loja.fornecedores.salvar(const Fornecedor(nome: 'Distribuidora Special Ltda', apelido: 'Fabinho Morcego'));
    expect(f.exibicao, 'Fabinho Morcego (Distribuidora Special Ltda)');
    expect((await loja.fornecedores.listar(filtro: 'morcego')).single.id, f.id);

    final golden = await loja.produtos.inserir(racaoGranel(venda: 1000).copyWith(marca: 'Golden', idFornecedor: f.id));
    final gato = await loja.produtos.inserir(const Produto(
        nome: 'Ração gato castrado', categoria: 'racao', especie: 'gatos', marca: 'Golden', precoVenda: 2000, departamento: 'racao_gatos'));
    final coca = await loja.produtos.inserir(const Produto(nome: 'Coca-Cola 2 L', subcategoria: 'Bebidas', precoVenda: 1200));

    expect(golden.depto, 'a_granel'); // granel sem departamento escolhido
    expect(coca.depto, 'refri');
    expect((await loja.produtos.listar(departamento: 'racao_gatos')).single.id, gato.id);
    expect((await loja.produtos.listar(idFornecedor: f.id)).single.nomeFornecedor, 'Fabinho Morcego');
    expect(await loja.produtos.marcas(), ['Golden']);
    expect(() => loja.produtos.inserir(const Produto(nome: 'X', precoVenda: 1, departamento: 'inexistente')),
        throwsA(isA<RegraException>()));

    // Reajuste só da marca Golden.
    expect(await loja.produtos.reajustar(percentual: 10, marca: 'golden'), 2);
    expect((await loja.produtos.buscar(coca.id!))!.precoVenda, 1200);
    // Reajuste de um produto específico.
    expect(await loja.produtos.reajustar(percentual: -50, idProdutos: [gato.id!]), 1);
    expect((await loja.produtos.buscar(gato.id!))!.precoVenda, 1100);
    expect((await loja.produtos.buscar(golden.id!))!.precoVenda, 1100);
    expect(rotulo(formasVenda, 'und_pct'), 'Pct');
  });

  test('venda identifica o vendedor; só o master registra em nome de outro', () async {
    final loja = await lojaTeste();
    final idKleber = await loja.auth.criarUsuario(nome: 'Kleber', login: 'kleber', senha: '123456');
    final p = await loja.produtos.inserir(alpiste(), estoqueInicial: 10);
    await loja.caixa.abrir(0);
    final item = [ItemVenda(idProduto: p.id, descricao: p.nome, quantidade: 1, precoUnitario: 850)];
    final v = await loja.vendas.registrar(itens: item, formaPagamento: 'pix', idVendedor: idKleber);
    final lista = await loja.vendas.listar(Periodo.dia(DateTime(2026, 12, 6)));
    expect(lista.firstWhere((x) => x['id_venda'] == v.id)['usuario'], 'Kleber');

    await loja.auth.atualizarAcesso(loja.sessao, idKleber, perfil: 'vendedor', ativo: false);
    expect(() => loja.vendas.registrar(itens: item, formaPagamento: 'pix', idVendedor: idKleber), throwsA(isA<RegraException>()));
  });

  test('master corrige nome e login de outro usuário', () async {
    final loja = await lojaTeste();
    final id = await loja.auth.criarUsuario(nome: 'Vendedor 1', login: 'vend1', senha: '123456');
    await loja.auth.atualizarDados(loja.sessao, id, nome: 'Kleber Souza', login: 'Kleber', cargo: 'Balcão');
    final u = (await loja.auth.buscar(id))!;
    expect((u.nome, u.login, u.cargo), ('Kleber Souza', 'kleber', 'Balcão'));
    expect(await loja.auth.entrar('kleber', '123456', Sessao()), ResultadoLogin.sucesso);
    expect(() => loja.auth.atualizarDados(loja.sessao, id, nome: 'X', login: 'admin'), throwsA(anything));
  });

  test('sangria com devolução ao caixa e resumo do fechamento por forma', () async {
    final loja = await lojaTeste();
    final p = await loja.produtos.inserir(alpiste(), estoqueInicial: 50);
    final idCaixa = await loja.caixa.abrir(10000);
    final item = [ItemVenda(idProduto: p.id, descricao: p.nome, quantidade: 2, precoUnitario: 1000)];
    await loja.vendas.registrar(itens: item, formaPagamento: 'dinheiro');
    await loja.vendas.registrar(itens: item, formaPagamento: 'pix');
    await loja.vendas.registrar(itens: item, formaPagamento: 'debito');
    await loja.vendas.registrar(itens: item, formaPagamento: 'credito');
    final c = await loja.clientes.salvar(Cliente(nome: 'Dona Maria', criadoEm: DateTime(2026)));
    await loja.vendas.registrar(itens: item, formaPagamento: 'ag_pagamento', idCliente: c.id, nomeCliente: c.nome);

    final porForma = await loja.caixa.vendasPorForma(idCaixa);
    expect(porForma, {'dinheiro': 2000, 'pix': 2000, 'debito': 2000, 'credito': 2000, 'ag_pagamento': 2000, 'total': 10000});

    await loja.caixa.sangriaOuSuprimento(sangria: true, valor: 5000, motivo: 'Pagar entregador');
    var sangrias = await loja.caixa.sangrias(idCaixa: idCaixa);
    expect(sangrias.single['devolvido'], 0);
    final idSangria = sangrias.single['id_movimento'] as int;
    await loja.caixa.devolverSangria(idSangria, valor: 2000);
    expect(() => loja.caixa.devolverSangria(idSangria, valor: 4000), throwsA(isA<RegraException>()));
    await loja.caixa.devolverSangria(idSangria);
    sangrias = await loja.caixa.sangrias(idCaixa: idCaixa);
    expect(sangrias.single['devolvido'], 5000);
    expect(sangrias.single['devolvido_em'], isNotNull);
    expect(() => loja.caixa.devolverSangria(idSangria), throwsA(isA<RegraException>()));

    final r = await loja.caixa.fechar(12000);
    expect(r['esperado_dinheiro'], 10000 + 2000); // fundo + venda em dinheiro (sangria devolvida)
    expect(r['diferenca'], 0);
  });

  test('aviso de recompra com dias escolhidos pelo administrador', () async {
    final loja = await lojaTeste(agora: DateTime(2026, 12, 6, 10));
    final p = await loja.produtos.inserir(alpiste(), estoqueInicial: 50);
    await loja.caixa.abrir(0);
    final antigo = await loja.clientes.salvar(Cliente(nome: 'Seu João', criadoEm: DateTime(2026)));
    final recente = await loja.clientes.salvar(Cliente(nome: 'Dona Rosa', criadoEm: DateTime(2026)));
    await loja.clientes.salvar(Cliente(nome: 'Nunca comprou', criadoEm: DateTime(2026)));
    final item = [ItemVenda(idProduto: p.id, descricao: p.nome, quantidade: 1, precoUnitario: 850)];
    await loja.vendas.registrar(itens: item, formaPagamento: 'pix', idCliente: antigo.id, quando: DateTime(2026, 11, 1));
    await loja.vendas.registrar(itens: item, formaPagamento: 'pix', idCliente: recente.id, quando: DateTime(2026, 12, 1));

    await loja.config.salvarDiasRecompra(20);
    final dias = (await loja.config.carregar()).diasRecompra;
    expect(dias, 20);
    final avisar = await loja.clientes.listar(situacao: 'recompra', diasRecompra: dias);
    expect(avisar.map((c) => c.nome), ['Seu João']);
    expect((await loja.clientes.listar(situacao: 'recompra', diasRecompra: 3)).length, 2);
    expect((await loja.clientes.ultimasCompras())[recente.id], DateTime(2026, 12, 1));
    expect(() => loja.config.salvarDiasRecompra(0), throwsA(isA<RegraException>()));
  });
}
