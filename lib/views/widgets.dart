import 'package:flutter/material.dart';

import 'tema.dart';

/// Cabeçalho com degradê e logo do Aviário Bom Jesus (sem fundo branco).
class Cabecalho extends StatelessWidget implements PreferredSizeWidget {
  final String titulo;
  final String? subtitulo;
  final Widget? acaoEsquerda;
  final Widget? acaoDireita;
  final bool logoGrande;

  const Cabecalho({
    super.key,
    required this.titulo,
    this.subtitulo,
    this.acaoEsquerda,
    this.acaoDireita,
    this.logoGrande = false,
  });

  @override
  Size get preferredSize => const Size.fromHeight(96);

  @override
  Widget build(BuildContext context) {
    final logo = Semantics(
      label: 'Logo Aviário Bom Jesus',
      image: true,
      child: Image.asset('assets/logo.png',
          width: logoGrande ? 72 : 58, height: logoGrande ? 70 : 56),
    );
    return Container(
      decoration: const BoxDecoration(
        gradient: Cores.degradeCabecalho,
        border: Border(bottom: BorderSide(color: Cores.amarelo, width: 5)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Row(
            children: [
              if (acaoEsquerda != null) ...[acaoEsquerda!, const SizedBox(width: 10)],
              if (logoGrande) ...[logo, const SizedBox(width: 8)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(titulo,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w700)),
                    if (subtitulo != null)
                      Text(subtitulo!,
                          style: const TextStyle(color: Colors.white, fontSize: 14)),
                  ],
                ),
              ),
              if (acaoDireita != null) acaoDireita!,
              if (!logoGrande) ...[const SizedBox(width: 6), logo],
            ],
          ),
        ),
      ),
    );
  }
}

/// Botão do cabeçalho com ícone + texto e área de toque >= 48 dp.
class BotaoCabecalho extends StatelessWidget {
  final IconData icone;
  final String rotulo;
  final VoidCallback onPressed;

  const BotaoCabecalho(
      {super.key, required this.icone, required this.rotulo, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: rotulo,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white70, width: 2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icone, color: Colors.white, size: 22),
              Text(rotulo,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

enum TipoAlerta { estoque, validade, vencido }

/// Selo de status que comunica por TEXTO + ÍCONE + COR (não depende só da cor).
class SeloStatus extends StatelessWidget {
  final TipoAlerta tipo;
  const SeloStatus(this.tipo, {super.key});

  @override
  Widget build(BuildContext context) {
    late final String texto;
    late final IconData icone;
    late final Color fg, bg, bd;
    switch (tipo) {
      case TipoAlerta.estoque:
        texto = 'Baixo';
        icone = Icons.warning_amber_rounded;
        fg = Cores.alerta;
        bg = Cores.alertaFundo;
        bd = Cores.alertaBorda;
        break;
      case TipoAlerta.validade:
        texto = 'Vencendo';
        icone = Icons.schedule;
        fg = Cores.perigoTexto;
        bg = Cores.perigoFundo;
        bd = Cores.perigoBorda;
        break;
      case TipoAlerta.vencido:
        texto = 'Vencido';
        icone = Icons.block;
        fg = Colors.white;
        bg = Cores.perigo;
        bd = Cores.perigo;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: bd, width: 1.5),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icone, size: 16, color: fg),
        const SizedBox(width: 4),
        Text(texto, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 13)),
      ]),
    );
  }
}

/// Mensagem de erro com ícone e texto orientativo.
class MensagemErro extends StatelessWidget {
  final String texto;
  const MensagemErro(this.texto, {super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: Cores.perigoFundo, borderRadius: BorderRadius.circular(10)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.warning_amber_rounded, color: Cores.perigo, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(texto,
                style: const TextStyle(
                    color: Cores.perigo, fontWeight: FontWeight.w600, fontSize: 14)),
          ),
        ]),
      ),
    );
  }
}
