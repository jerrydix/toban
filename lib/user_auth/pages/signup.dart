import 'package:flutter/material.dart';
import 'package:chores/data/session.dart';
import 'package:chores/user_auth/widgets/form_container.dart';
import 'package:flutter/services.dart';
import 'package:keybinder/keybinder.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/adaptive.dart';
import '../../widgets/legal_links.dart';
import '../auth_flow.dart';
import '../widgets/invite_hint.dart';
import '../widgets/provider_buttons.dart';

class SignUpPage extends StatefulWidget {
  const SignUpPage({super.key});

  @override
  State<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {

  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final enterButton = Keybinding.from({LogicalKeyboardKey.enter});

  @override
  void initState() {
    super.initState();
    Keybinder.bind(enterButton, onPressed);
  }

  void onPressed() {
    // The key binding is global, see LoginPage.
    if (ModalRoute.of(context)?.isCurrent ?? false) _signUp();
  }

  @override
  void dispose() {
    Keybinder.remove(enterButton, onPressed);
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    AppLocalizations loc = AppLocalizations.of(context)!;

    return SelectablePage(child: Scaffold(
      body: Center(
        // Scrolls because the keyboard leaves too little room for the form.
        child: SingleChildScrollView(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  "assets/logo.png",
                  width: 125,
                  height: 125,
                ),
                const SizedBox(
                  height: 30,
                ),
                Text(
                  loc.signup,
                  style: const TextStyle(fontSize: 27, fontWeight: FontWeight.bold),
                ),
                const SizedBox(
                  height: 30,
                ),
                const InviteHint(),
                FormContainer(
                  controller: _usernameController,
                  hintText: loc.uname,
                  isPasswordField: false,
                ),
                const SizedBox(
                  height: 10,
                ),
                FormContainer(
                  controller: _emailController,
                  hintText: loc.email,
                  isPasswordField: false,
                ),
                const SizedBox(
                  height: 10,
                ),
                FormContainer(
                  controller: _passwordController,
                  hintText: loc.pw,
                  isPasswordField: true,
                ),
                const SizedBox(
                  height: 30,
                ),
                MainButton(label: loc.signup_b, onPressed: _signUp),
                const SizedBox(height: 20,),
                ProviderButtons(onPasskey: _signUpWithPasskey),
                Row(mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(loc.haveAccount),
                    const SizedBox(width: 5,),
                    InkWell(
                        onTap: () {
                          // Step back to the login page underneath rather
                          // than stacking a second copy of it over Wrapper.
                          if (Navigator.canPop(context)) {
                            Navigator.pop(context);
                          }
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Text(loc.login_b, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold),))
                  ],
                ),
                const LegalLinks(),
              ],
            ),
          ),
        ),
      ),
    ),);
  }

  Future<void> _signUpWithPasskey() async {
    final [name, email] = [
      _usernameController.text.trim(),
      _emailController.text.trim(),
    ];
    if (email.isEmpty) {
      return messageTo(context)(AppLocalizations.of(context)!.passkey_sign_up);
    }
    await runAuthFlow(
        context, () => Session.signUpWithPasskey(name: name, email: email));
  }

  Future<void> _signUp() => runAuthFlow(
      context,
      () => Session.signUp(
          name: _usernameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text));
}
