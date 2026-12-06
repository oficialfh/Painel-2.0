import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../models/modelos.dart';
import '../services/loja.dart';
import '../services/relatorio_pdf.dart';
import 'widgets.dart';

/// Botão "Relatório PDF": gera o relatório do período com a logo e abre a
/// visualização para imprimir, salvar ou compartilhar.
class BotaoPdf extends StatefulWidget {
  final Periodo periodo;
  final String titulo;
  const BotaoPdf({super.key, required this.periodo, this.titulo = 'Relatório gerencial'});

  @override
  State<BotaoPdf> createState() => _BotaoPdfState();
}

class _BotaoPdfState extends State<BotaoPdf> {
  bool _gerando = false;

  Future<void> _gerar() async {
    final loja = context.read<Loja>();
    setState(() => _gerando = true);
    try {
      final logo = (await rootBundle.load('assets/logo.png')).buffer.asUint8List();
      final bytes = await RelatorioPdf.gerar(loja, widget.periodo, logoPadrao: logo, titulo: widget.titulo);
      final nome = 'relatorio_${widget.periodo.rotulo.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}.pdf';
      await Printing.layoutPdf(onLayout: (_) async => bytes, name: nome);
    } catch (e) {
      if (mounted) mostrarMensagem(context, 'Não foi possível gerar o PDF: $e', erro: true);
    } finally {
      if (mounted) setState(() => _gerando = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        onPressed: _gerando ? null : _gerar,
        icon: _gerando
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.picture_as_pdf),
        label: const Text('Relatório PDF'),
      );
}
