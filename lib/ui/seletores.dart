import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/enums.dart';
import '../models/modelos.dart';
import '../services/loja.dart';
import '../utils/formatters.dart';
import 'widgets.dart';

/// Busca e escolhe um produto (nome, marca ou código de barras).
Future<Produto?> escolherProduto(BuildContext context, {String titulo = 'Escolher produto'}) =>
    showDialog<Produto>(context: context, builder: (c) => _Busca<Produto>(
          titulo: titulo,
          rotulo: 'Nome, marca ou código de barras',
          buscar: (loja, t) => loja.produtos.listar(texto: t, limite: 80),
          item: (p) => ListTile(
            leading: Miniatura(p.foto, tamanho: 40),
            title: Text(p.nome),
            subtitle: Text('${rotulo(formasVenda, p.formaVenda)} · estoque ${Fmt.qtd(p.quantidade)}'),
            trailing: Text('${Fmt.moeda(p.precoVenda)}${p.granel ? '/kg' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ));

/// Busca e escolhe um cliente.
Future<Cliente?> escolherCliente(BuildContext context) => showDialog<Cliente>(
    context: context,
    builder: (c) => _Busca<Cliente>(
          titulo: 'Escolher cliente',
          rotulo: 'Nome ou telefone',
          buscar: (loja, t) => loja.clientes.listar(filtro: t),
          item: (cl) => ListTile(
            leading: Miniatura(cl.foto, icone: Icons.person, tamanho: 40, redonda: true),
            title: Text(cl.nome),
            subtitle: cl.telefone == null ? null : Text(cl.telefone!),
          ),
        ));

class _Busca<T> extends StatefulWidget {
  final String titulo;
  final String rotulo;
  final Future<List<T>> Function(Loja, String) buscar;
  final Widget Function(T) item;
  const _Busca({required this.titulo, required this.rotulo, required this.buscar, required this.item});

  @override
  State<_Busca<T>> createState() => _BuscaState<T>();
}

class _BuscaState<T> extends State<_Busca<T>> {
  String _t = '';

  @override
  Widget build(BuildContext context) {
    final loja = context.read<Loja>();
    return AlertDialog(
      title: Text(widget.titulo),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 520,
        height: 480,
        child: Column(children: [
          TextField(
            autofocus: true,
            decoration: InputDecoration(labelText: widget.rotulo, prefixIcon: const Icon(Icons.search)),
            onChanged: (v) => setState(() => _t = v),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Dados<List<T>>(
              chave: _t,
              carregar: () => widget.buscar(loja, _t),
              construir: (context, l) => l.isEmpty
                  ? const Vazio('Nada encontrado.')
                  : ListView.builder(
                      itemCount: l.length,
                      itemBuilder: (context, i) => InkWell(onTap: () => Navigator.pop(context, l[i]), child: widget.item(l[i])),
                    ),
            ),
          ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar'))],
    );
  }
}
