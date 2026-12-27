import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:chores/data/providers/authentication_provider.dart';
import 'package:chores/user_auth/widgets/form_container.dart';
import 'package:flutter/services.dart';
import 'package:keybinder/keybinder.dart';
import '../../l10n/app_localizations.dart';
import '../auth_flow.dart';
import '../widgets/auth_button.dart';
import 'package:chores/data/user_repository.dart';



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

    return SelectionArea(child: Scaffold(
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
                    fit: BoxFit.cover,),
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
                Material(
                  color: Theme.of(context).colorScheme.secondary,
                  borderRadius: BorderRadius.circular(30),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(30),
                    splashColor: Theme.of(context).colorScheme.surfaceTint.withValues(alpha: 0.75),
                    enableFeedback: true,
                    onTap: _signUp,
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 400),
                      width: double.infinity,
                      height: 45,
                      decoration: BoxDecoration(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Center(child: Text(loc.signup_b, style: TextStyle(color: Theme.of(context).colorScheme.surface, fontWeight: FontWeight.bold, fontSize: 17),)),
                    ),
                  ),
                ),
                const SizedBox(height: 20,),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Expanded(
                          child: Divider(
                            thickness: 0.5,
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(loc.or, style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5)),),
                        ),
                        Expanded(
                          child: Divider(
                            thickness: 0.5,
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                      ],
                    )
                ),
                const SizedBox(height: 20,),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AuthButton(imagePath: "assets/google_logo.png", onTap: _signUpWithGoogle),
                    const SizedBox(width: 25,),
                    AuthButton(imagePath: "assets/github-mark.png", onTap: _signUpWithGithub),
                  ],
                ),
                const SizedBox(height: 20,),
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
                )
              ],
            ),
          ),
        ),
      ),
    ),);
  }

  Future<void> _signUp() {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    // Housemates see this name in the rota, so never leave it blank.
    final typedName = _usernameController.text.trim();
    final username = typedName.isEmpty ? email.split('@').first : typedName;

    return runAuthFlow(context, () async {
      final credential = await AuthenticationProvider(FirebaseAuth.instance)
          .signUp(email: email, password: password);
      final user = credential.user!;
      await UserRepository.createUserDoc(user.uid, username);
      try {
        await user.updateDisplayName(username);
      } catch (e) {
        // Only a copy: the app reads the name from the document above.
        debugPrint('Setting the display name failed: $e');
      }
    });
  }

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
