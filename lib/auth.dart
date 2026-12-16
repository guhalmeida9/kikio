import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'links.dart';
import 'articles.dart';


// Configuração pública do app web no Firebase (não é segredo).
const _options = FirebaseOptions(
  apiKey: 'AIzaSyC9qDEIweTDPNdPezx4fecYSrlPd0jgvq8',
  authDomain: 'kikio-4f8bd.firebaseapp.com',
  projectId: 'kikio-4f8bd',
  storageBucket: 'kikio-4f8bd.firebasestorage.app',
  messagingSenderId: '202406246671',
  appId: '1:202406246671:web:189ca71c29737484c4267a',
);

// App Android no mesmo projeto. O App ID vem do build (variável
// FIREBASE_ANDROID_APP_ID no GitHub); sem ele o APK funciona sem login.
const _androidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');

FirebaseOptions? _platformOptions() {
  if (kIsWeb) return _options;
  if (defaultTargetPlatform == TargetPlatform.android && _androidAppId.isNotEmpty) {
    return FirebaseOptions(
      apiKey: _options.apiKey,
      appId: _androidAppId,
      messagingSenderId: _options.messagingSenderId,
      projectId: _options.projectId,
      storageBucket: _options.storageBucket,
    );
  }
  return null;
}

class AuthService {
  // Login no site e no Android (quando o APK foi gerado com o App ID).
  static bool available = false;

  static Future<void> init() async {
    final opts = _platformOptions();
    if (opts == null) return;
    try {
      await Firebase.initializeApp(options: opts);
      available = true;
    } catch (_) {
      available = false;
    }
  }

  static Stream<bool> get signedIn =>
      FirebaseAuth.instance.authStateChanges().map((u) => u != null);

  static Future<void> signUp(String email, String pass) async {
    await FirebaseAuth.instance
        .createUserWithEmailAndPassword(email: email, password: pass);
  }

  static Future<void> signIn(String email, String pass) async {
    await FirebaseAuth.instance
        .signInWithEmailAndPassword(email: email, password: pass);
  }

  static Future<void> google() async {
    if (kIsWeb) {
      await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider());
    } else {
      await FirebaseAuth.instance.signInWithProvider(GoogleAuthProvider());
    }
  }

  static Future<void> resetPassword(String email) async {
    await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
  }

  static Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
  }

  static String? get email => FirebaseAuth.instance.currentUser?.email;

  static bool get usesPassword =>
      FirebaseAuth.instance.currentUser?.providerData
          .any((p) => p.providerId == 'password') ??
      false;

  static Future<void> openPrivacy() async {
    try {
      await openSitePage(privacyPath);
    } catch (_) {}
  }

  // Exclui a conta. Pede a confirmação de novo (senha ou Google) antes de apagar.
  static Future<void> deleteAccount({String? password}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    if (usesPassword) {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: user.email ?? '', password: password ?? ''),
      );
    } else {
      if (kIsWeb) {
        await user.reauthenticateWithPopup(GoogleAuthProvider());
      } else {
        await user.reauthenticateWithProvider(GoogleAuthProvider());
      }
    }
    await user.delete();
  }

  // Mensagens em português. Texto vazio = não mostrar nada (ex.: fechou o popup).
  static String errorPt(Object e) {
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'invalid-email':
          return 'E-mail inválido.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'E-mail ou senha incorretos.';
        case 'email-already-in-use':
          return 'Já existe uma conta com esse e-mail. Toque em "Logar".';
        case 'weak-password':
          return 'Senha fraca. Use pelo menos 6 caracteres.';
        case 'too-many-requests':
          return 'Muitas tentativas. Espere um pouco e tente de novo.';
        case 'network-request-failed':
          return 'Sem conexão. Verifique sua internet.';
        case 'popup-closed-by-user':
        case 'cancelled-popup-request':
          return '';
        case 'popup-blocked':
          return 'O navegador bloqueou a janela do Google. Libere pop-ups para este site.';
        case 'unauthorized-domain':
          return 'Este endereço ainda não foi liberado no Firebase.';
        case 'operation-not-allowed':
          return 'Esse tipo de login não está ativado.';
      }
    }
    return 'Não foi possível concluir agora. Tente novamente.';
  }
}

class AuthPage extends StatefulWidget {
  final bool signup;
  const AuthPage({super.key, required this.signup});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  late bool signup = widget.signup;
  final email = TextEditingController();
  final pass = TextEditingController();
  final pass2 = TextEditingController();
  bool busy = false;
  String? error, info;

  @override
  void dispose() {
    email.dispose();
    pass.dispose();
    pass2.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
      info = null;
    });
    try {
      await action();
      // Deu certo: volta para a raiz, que agora mostra o app.
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      final msg = AuthService.errorPt(e);
      if (mounted) setState(() => error = msg.isEmpty ? null : msg);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _submit() {
    final e = email.text.trim();
    final p = pass.text;
    if (!e.contains('@') || !e.contains('.')) {
      setState(() => error = 'Digite um e-mail válido.');
      return;
    }
    if (p.length < 6) {
      setState(() => error = 'A senha precisa ter pelo menos 6 caracteres.');
      return;
    }
    if (signup && p != pass2.text) {
      setState(() => error = 'As senhas não são iguais.');
      return;
    }
    _run(() => signup ? AuthService.signUp(e, p) : AuthService.signIn(e, p));
  }

  Future<void> _reset() async {
    final e = email.text.trim();
    if (!e.contains('@')) {
      setState(() => error = 'Digite seu e-mail acima para recuperar a senha.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
      info = null;
    });
    try {
      await AuthService.resetPassword(e);
      if (mounted) {
        setState(() =>
            info = 'Se esse e-mail tiver conta, enviamos um link para criar uma nova senha.');
      }
    } catch (err) {
      final msg = AuthService.errorPt(err);
      if (mounted) setState(() => error = msg.isEmpty ? null : msg);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: const Color(0xFF16171A),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0x14FFFFFF)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0x14FFFFFF)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(signup ? 'Criar conta' : 'Entrar')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(
            padding: const EdgeInsets.all(24),
            shrinkWrap: true,
            children: [
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: _dec('E-mail'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pass,
                obscureText: true,
                decoration: _dec('Senha'),
              ),
              if (signup) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: pass2,
                  obscureText: true,
                  decoration: _dec('Repita a senha'),
                ),
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(error!, style: const TextStyle(color: Colors.redAccent)),
                ),
              if (info != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(info!, style: const TextStyle(color: Colors.greenAccent)),
                ),
              const SizedBox(height: 20),
              SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    shape: const StadiumBorder(),
                  ),
                  child: busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(signup ? 'Criar conta' : 'Entrar',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
              if (!signup)
                TextButton(
                  onPressed: busy ? null : _reset,
                  child: const Text('Esqueci minha senha'),
                ),
              const SizedBox(height: 8),
              SizedBox(
                height: 50,
                child: OutlinedButton.icon(
                  onPressed: busy ? null : () => _run(AuthService.google),
                  icon: const Icon(Icons.account_circle_outlined),
                  label: const Text('Continuar com o Google'),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: TextButton(
                  onPressed: AuthService.openPrivacy,
                  child: Text(
                    signup
                        ? 'Ao criar a conta você concorda com a Política de privacidade'
                        : 'Política de privacidade',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(signup ? 'Já tem uma conta? ' : 'Não tem conta? ',
                      style: const TextStyle(color: Colors.white70)),
                  InkWell(
                    onTap: busy
                        ? null
                        : () => setState(() {
                              signup = !signup;
                              error = null;
                              info = null;
                            }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(signup ? 'Entrar' : 'Criar conta',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Menu da conta (no topo do app): e-mail, privacidade, sair e excluir conta.
class AccountMenu extends StatelessWidget {
  const AccountMenu({super.key});

  Future<void> _confirmDelete(BuildContext context) async {
    final passCtrl = TextEditingController();
    final needsPassword = AuthService.usesPassword;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Excluir minha conta?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
                'Sua conta e seu e-mail serão apagados e isso não pode ser desfeito. '
                'Seus times favoritos continuam salvos só neste aparelho.'),
            const SizedBox(height: 12),
            if (needsPassword)
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Digite sua senha para confirmar',
                  border: OutlineInputBorder(),
                ),
              )
            else
              const Text('Vamos pedir para você entrar com o Google de novo, para confirmar.'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Excluir', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    final pw = passCtrl.text;
    if (ok != true || !context.mounted) return;
    try {
      await AuthService.deleteAccount(password: pw);
    } catch (e) {
      final msg = AuthService.errorPt(e);
      if (msg.isNotEmpty && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.account_circle_outlined),
      tooltip: 'Conta',
      onSelected: (v) {
        if (v == 'privacy') AuthService.openPrivacy();
        if (v == 'newsroom') {
          Navigator.push(context, MaterialPageRoute(builder: (_) => const NewsroomPage()));
        }
        if (v == 'logout') AuthService.signOut();
        if (v == 'delete') _confirmDelete(context);
      },
      itemBuilder: (c) => [
        PopupMenuItem<String>(enabled: false, child: Text(AuthService.email ?? 'Conta')),
        if (Articles.isEditor.value)
          const PopupMenuItem<String>(value: 'newsroom', child: Text('Redação (escrever notícias)')),
        const PopupMenuItem<String>(value: 'privacy', child: Text('Política de privacidade')),
        const PopupMenuItem<String>(value: 'logout', child: Text('Sair')),
        const PopupMenuItem<String>(value: 'delete', child: Text('Excluir minha conta')),
      ],
    );
  }
}
