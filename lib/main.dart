import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import 'data/app_database.dart';
import 'data/plataforma/fabrica_banco.dart';
import 'services/auth_service.dart';
import 'services/loja.dart';
import 'services/sessao.dart';
import 'ui/login_page.dart';
import 'ui/shell.dart';
import 'ui/tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  configurarFabricaBanco();
  final db = await AppDatabase.abrir();
  runApp(PainelApp(
    db: db,
    // Na web o Argon2id roda em JavaScript: usa a configuração OWASP
    // alternativa (7 MiB, 5 iterações) para o login continuar rápido.
    parametrosHash: plataformaWeb ? const ParametrosHash(memoriaKb: 7168, iteracoes: 5) : const ParametrosHash(),
  ));
}

/// Composição: um único [Loja] (regras de negócio) e a [Sessao] do usuário.
class PainelApp extends StatefulWidget {
  final Database db;
  final ParametrosHash parametrosHash;
  final DateTime Function()? agora;
  const PainelApp({super.key, required this.db, this.parametrosHash = const ParametrosHash(), this.agora});

  @override
  State<PainelApp> createState() => _PainelAppState();
}

class _PainelAppState extends State<PainelApp> {
  late final Sessao sessao = Sessao();
  late final Loja loja = Loja(widget.db, sessao, parametrosHash: widget.parametrosHash, agora: widget.agora);

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: sessao),
        ChangeNotifierProvider.value(value: loja),
      ],
      child: MaterialApp(
        title: 'Painel 2.0 · Aviário Bom Jesus',
        debugShowCheckedModeBanner: false,
        theme: temaApp(),
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const PortaoAcesso(),
      ),
    );
  }
}

/// Nenhum dado aparece antes da senha. Após 5 min em segundo plano a
/// sessão é encerrada e a senha volta a ser exigida.
class PortaoAcesso extends StatefulWidget {
  const PortaoAcesso({super.key});

  @override
  State<PortaoAcesso> createState() => _PortaoAcessoState();
}

class _PortaoAcessoState extends State<PortaoAcesso> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final sessao = context.read<Sessao>();
    if (state == AppLifecycleState.paused) {
      sessao.marcarSegundoPlano(DateTime.now());
    } else if (state == AppLifecycleState.resumed) {
      sessao.retomar(DateTime.now());
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<Sessao>();
    if (!sessao.ativa) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final nav = Navigator.maybeOf(context);
        if (nav != null && nav.canPop()) nav.popUntil((r) => r.isFirst);
      });
      return const LoginPage();
    }
    return const AppShell();
  }
}
