import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import 'data/app_database.dart';
import 'data/caixa_repository.dart';
import 'data/cliente_repository.dart';
import 'data/financeiro_repository.dart';
import 'data/plataforma/fabrica_banco.dart';
import 'data/produto_repository.dart';
import 'data/venda_repository.dart';
import 'services/auth_service.dart';
import 'services/sessao.dart';
import 'viewmodels/auth_viewmodel.dart';
import 'viewmodels/caixa_viewmodel.dart';
import 'viewmodels/cliente_viewmodel.dart';
import 'viewmodels/estoque_viewmodel.dart';
import 'viewmodels/financeiro_viewmodel.dart';
import 'viewmodels/venda_viewmodel.dart';
import 'views/inicio_view.dart';
import 'views/login_view.dart';
import 'views/tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  configurarFabricaBanco();
  final db = await AppDatabase.abrir();
  runApp(Atv1App(
    db: db,
    // Na web o Argon2id roda em Dart compilado para JavaScript: usa a outra
    // configuração recomendada pela OWASP (7 MiB, 5 iterações) para manter o
    // login responsivo no navegador.
    parametrosHash: plataformaWeb
        ? const ParametrosHash(memoriaKb: 7168, iteracoes: 5)
        : const ParametrosHash(),
  ));
}

/// Composição das camadas (MVVM + Repository) e injeção via Provider.
class Atv1App extends StatefulWidget {
  final Database db;
  final ParametrosHash parametrosHash;

  const Atv1App({
    super.key,
    required this.db,
    this.parametrosHash = const ParametrosHash(),
  });

  @override
  State<Atv1App> createState() => _Atv1AppState();
}

class _Atv1AppState extends State<Atv1App> {
  late final Sessao sessao = Sessao();
  late final ProdutoRepository produtos = ProdutoRepository(widget.db);
  late final VendaRepository vendas = VendaRepository(widget.db);
  late final CaixaRepository caixa = CaixaRepository(widget.db);
  late final ClienteRepository clientes = ClienteRepository(widget.db);
  late final FinanceiroRepository financeiro = FinanceiroRepository(widget.db);
  late final AuthService auth =
      AuthService(widget.db, parametros: widget.parametrosHash);

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: sessao),
        ChangeNotifierProvider(create: (_) => AuthViewModel(auth, sessao)..iniciar()),
        ChangeNotifierProvider(create: (_) => EstoqueViewModel(produtos, sessao)),
        ChangeNotifierProvider(create: (_) => VendaViewModel(vendas, produtos, sessao)),
        ChangeNotifierProvider(create: (_) => CaixaViewModel(caixa, sessao)),
        ChangeNotifierProvider(create: (_) => ClienteViewModel(clientes, sessao)),
        ChangeNotifierProvider(create: (_) => FinanceiroViewModel(financeiro)),
      ],
      child: MaterialApp(
        title: 'Aviário Bom Jesus',
        debugShowCheckedModeBanner: false,
        theme: temaApp(),
        home: const PortaoAcesso(),
      ),
    );
  }
}

/// Nenhum dado aparece antes da senha. Após 5 min em segundo plano,
/// a sessão é encerrada e a senha volta a ser exigida (RNF01).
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
    } else if (state == AppLifecycleState.detached) {
      sessao.encerrar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthViewModel>();
    final sessao = context.watch<Sessao>();
    if (auth.carregando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!sessao.ativa) {
      // Limpa a pilha de navegação ao encerrar a sessão.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final nav = Navigator.maybeOf(context);
        if (nav != null && nav.canPop()) nav.popUntil((r) => r.isFirst);
      });
      return const LoginView();
    }
    return const InicioView();
  }
}
