import 'package:chores/user_auth/widgets/auth_button.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:chores/user_auth/widgets/form_container.dart';
import 'package:chores/user_auth/auth_flow.dart';
import 'package:chores/user_auth/pages/signup.dart';
import 'package:chores/data/providers/authentication_provider.dart';
import 'package:flutter/services.dart';
import 'package:keybinder/keybinder.dart';
import '../../l10n/app_localizations.dart';
import 'package:chores/data/user_repository.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _emailResetController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final enterButton = Keybinding.from({LogicalKeyboardKey.enter});

  @override
  void initState() {
    super.initState();
    Keybinder.bind(enterButton, onPressed);
  }

  void onPressed() {
    // The key binding is global: without this check Enter also submits this
    // form from the sign-up page, the reset dialog or behind the spinner.
    if (ModalRoute.of(context)?.isCurrent ?? false) _signIn();
  }

  @override
  void dispose() {
    Keybinder.remove(enterButton, onPressed);
    _emailController.dispose();
    _emailResetController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _resetPassword() async {
    final errorColor = Theme.of(context).colorScheme.error;
    try {
      await AuthenticationProvider(FirebaseAuth.instance)
          .sendPasswordResetEmail(_emailResetController.text.trim());
    } catch (e) {
      debugPrint('Password reset failed: $e');
      showAuthError(e, errorColor);
    }
  }

  Future openForgotPasswordDialog() async {
    return showDialog(
        barrierDismissible: true,
        //animationType: DialogTransitionType.fade,
        //duration: const Duration(milliseconds: 300),
        context: context,
        builder: (context) {
          return StatefulBuilder(builder: (context, setState) {
            return AlertDialog(
              title: Text(AppLocalizations.of(context)!.reset_pw),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(AppLocalizations.of(context)!.reset_pw_t),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _emailResetController,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: AppLocalizations.of(context)!.email,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                    onPressed: () {
                      _emailResetController.clear();
                      Navigator.pop(context);
                    },
                    child: Text(AppLocalizations.of(context)!.cancel)),
                TextButton(
                    onPressed: () {
                      _resetPassword();
                      _emailResetController.clear();
                      Navigator.pop(context);
                    },
                    child: Text(AppLocalizations.of(context)!.reset_pw_b)),
              ],
            );
          });
        }).then((value) => _emailResetController.clear());
  }

  @override
  Widget build(BuildContext context) {
    AppLocalizations loc = AppLocalizations.of(context)!;

    return SelectionArea(
      child: Scaffold(
        body: Center(
          // Scrolls because the keyboard leaves too little room for the form.
          child: SingleChildScrollView(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 400),
              padding: const EdgeInsets.symmetric(horizontal: 15),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: Image.asset(
                      "assets/logo.png",
                      width: 125,
                      height: 125,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(
                    height: 30,
                  ),
                  Text(
                    loc.login,
                    style: const TextStyle(
                        fontSize: 27, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(
                    height: 30,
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
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2.5, right: 2),
                      child: InkWell(
                          onTap: () {
                            openForgotPasswordDialog();
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Text(
                            loc.forgot_pw,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.right,
                          )),
                    ),
                  ]),
                  const SizedBox(
                    height: 20,
                  ),
                  Material(
                    color: Theme.of(context).colorScheme.secondary,
                    borderRadius: BorderRadius.circular(30),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(30),
                      splashColor: Theme.of(context)
                          .colorScheme
                          .surfaceTint
                          .withValues(alpha: 0.75),
                      enableFeedback: true,
                      onTap: _signIn,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 400),
                        width: double.infinity,
                        height: 45,
                        decoration: BoxDecoration(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Center(
                            child: Text(
                          loc.login_b,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.surface,
                              fontWeight: FontWeight.bold,
                              fontSize: 17),
                        )),
                      ),
                    ),
                  ),
                  const SizedBox(
                    height: 20,
                  ),
                  Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          Expanded(
                            child: Divider(
                              thickness: 0.5,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              loc.or,
                              style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.5)),
                            ),
                          ),
                          Expanded(
                            child: Divider(
                              thickness: 0.5,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                        ],
                      )),
                  const SizedBox(
                    height: 20,
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AuthButton(
                          imagePath: "assets/google_logo.png",
                          onTap: _signUpWithGoogle),
                      const SizedBox(
                        width: 25,
                      ),
                      AuthButton(
                          imagePath: "assets/github-mark.png",
                          onTap: _signUpWithGithub),
                    ],
                  ),
                  const SizedBox(
                    height: 20,
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(loc.noAccount),
                      const SizedBox(
                        width: 5,
                      ),
                      InkWell(
                          onTap: () {
                            // Push, never wipe: Wrapper owns the root
                            // route and does all post-auth routing, so
                            // removing it leaves nothing to route with.
                            Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (context) => const SignUpPage()));
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Text(
                            loc.signup_b,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.primary,
                                fontWeight: FontWeight.bold),
                          ))
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _signIn() => runAuthFlow(
      context,
      () => AuthenticationProvider(FirebaseAuth.instance).signIn(
          email: _emailController.text.trim(),
          password: _passwordController.text));

  Future<void> _signUpWithGoogle() => runAuthFlow(context, () async {
        final credential = await AuthenticationProvider(FirebaseAuth.instance)
            .signInWithGoogle();
        // Creates users/{uid} on first OAuth sign-in.
        await UserRepository.ensureUserDoc(credential.user!);
      });

  Future<void> _signUpWithGithub() => runAuthFlow(context, () async {
        final credential = await AuthenticationProvider(FirebaseAuth.instance)
            .signInWithGitHub();
        await UserRepository.ensureUserDoc(credential.user!);
      });
}
