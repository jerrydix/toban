import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_el.dart';
import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('el'),
    Locale('en'),
    Locale('ru'),
    Locale('zh')
  ];

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @dashboard.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get dashboard;

  /// No description provided for @overview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get overview;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @notEnable.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notEnable;

  /// No description provided for @notInterval.
  ///
  /// In en, this message translates to:
  /// **'Notification schedule'**
  String get notInterval;

  /// No description provided for @sys.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get sys;

  /// No description provided for @dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get dark;

  /// No description provided for @light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get light;

  /// No description provided for @monday.
  ///
  /// In en, this message translates to:
  /// **'Once a week (Monday)'**
  String get monday;

  /// No description provided for @sunday.
  ///
  /// In en, this message translates to:
  /// **'Once a week (Saturday)'**
  String get sunday;

  /// No description provided for @twice.
  ///
  /// In en, this message translates to:
  /// **'Twice a week'**
  String get twice;

  /// No description provided for @every.
  ///
  /// In en, this message translates to:
  /// **'Every day (lmao)'**
  String get every;

  /// No description provided for @info.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get info;

  /// No description provided for @options.
  ///
  /// In en, this message translates to:
  /// **'Options'**
  String get options;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @friday.
  ///
  /// In en, this message translates to:
  /// **'Once a week (Wednesday)'**
  String get friday;

  /// No description provided for @en.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get en;

  /// No description provided for @de.
  ///
  /// In en, this message translates to:
  /// **'Deutsch'**
  String get de;

  /// No description provided for @ru.
  ///
  /// In en, this message translates to:
  /// **'Русский'**
  String get ru;

  /// No description provided for @el.
  ///
  /// In en, this message translates to:
  /// **'Ελληνικά'**
  String get el;

  /// No description provided for @zh.
  ///
  /// In en, this message translates to:
  /// **'中文（简体）'**
  String get zh;

  /// No description provided for @or.
  ///
  /// In en, this message translates to:
  /// **'Or continue with'**
  String get or;

  /// No description provided for @leave_wg.
  ///
  /// In en, this message translates to:
  /// **'Leave shared apartment'**
  String get leave_wg;

  /// No description provided for @leave_wg_t.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to leave the shared apartment?'**
  String get leave_wg_t;

  /// No description provided for @wg_settings.
  ///
  /// In en, this message translates to:
  /// **'Shared apartment options'**
  String get wg_settings;

  /// No description provided for @forgot_pw.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgot_pw;

  /// No description provided for @reset_pw.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get reset_pw;

  /// No description provided for @reset_pw_t.
  ///
  /// In en, this message translates to:
  /// **'Enter your email address and receive a link to reset your password.'**
  String get reset_pw_t;

  /// No description provided for @reset_pw_b.
  ///
  /// In en, this message translates to:
  /// **'Send reset link'**
  String get reset_pw_b;

  /// No description provided for @new_wg.
  ///
  /// In en, this message translates to:
  /// **'Create new shared apartment'**
  String get new_wg;

  /// No description provided for @wg_name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get wg_name;

  /// No description provided for @wg_use_template.
  ///
  /// In en, this message translates to:
  /// **'Use chores template'**
  String get wg_use_template;

  /// No description provided for @wg_full.
  ///
  /// In en, this message translates to:
  /// **'This WG is full, you cannot join.'**
  String get wg_full;

  /// No description provided for @something_wrong.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get something_wrong;

  /// No description provided for @no_connection.
  ///
  /// In en, this message translates to:
  /// **'No connection to the server.'**
  String get no_connection;

  /// No description provided for @not_saved.
  ///
  /// In en, this message translates to:
  /// **'Not saved. Please check your connection and try again.'**
  String get not_saved;

  /// No description provided for @wrong_login.
  ///
  /// In en, this message translates to:
  /// **'Wrong email address or password.'**
  String get wrong_login;

  /// No description provided for @email_taken.
  ///
  /// In en, this message translates to:
  /// **'There is already an account with this email address.'**
  String get email_taken;

  /// No description provided for @email_invalid.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid email address.'**
  String get email_invalid;

  /// No description provided for @password_short.
  ///
  /// In en, this message translates to:
  /// **'The password needs at least 8 characters.'**
  String get password_short;

  /// No description provided for @garbage.
  ///
  /// In en, this message translates to:
  /// **'Garbage Master'**
  String get garbage;

  /// No description provided for @g100plastic.
  ///
  /// In en, this message translates to:
  /// **'Plastic waste'**
  String get g100plastic;

  /// No description provided for @g101residual.
  ///
  /// In en, this message translates to:
  /// **'Residual waste'**
  String get g101residual;

  /// No description provided for @g102organic.
  ///
  /// In en, this message translates to:
  /// **'Organic waste'**
  String get g102organic;

  /// No description provided for @g103paper.
  ///
  /// In en, this message translates to:
  /// **'Paper waste'**
  String get g103paper;

  /// No description provided for @g104glass.
  ///
  /// In en, this message translates to:
  /// **'Glass waste'**
  String get g104glass;

  /// No description provided for @g105bottles.
  ///
  /// In en, this message translates to:
  /// **'Return bottles'**
  String get g105bottles;

  /// No description provided for @bathroom.
  ///
  /// In en, this message translates to:
  /// **'Bathroom Master'**
  String get bathroom;

  /// No description provided for @b206mirrors.
  ///
  /// In en, this message translates to:
  /// **'Clean mirrors'**
  String get b206mirrors;

  /// No description provided for @b207sink.
  ///
  /// In en, this message translates to:
  /// **'Clean sink'**
  String get b207sink;

  /// No description provided for @b208bath.
  ///
  /// In en, this message translates to:
  /// **'Clean bath'**
  String get b208bath;

  /// No description provided for @b209toilet.
  ///
  /// In en, this message translates to:
  /// **'Clean toilet'**
  String get b209toilet;

  /// No description provided for @b210dust.
  ///
  /// In en, this message translates to:
  /// **'Wipe dust on shelf and surfaces'**
  String get b210dust;

  /// No description provided for @b211carpet.
  ///
  /// In en, this message translates to:
  /// **'Change carpet'**
  String get b211carpet;

  /// No description provided for @b212towel.
  ///
  /// In en, this message translates to:
  /// **'Change towel'**
  String get b212towel;

  /// No description provided for @b213b_waste.
  ///
  /// In en, this message translates to:
  /// **'Take out bathroom waste'**
  String get b213b_waste;

  /// No description provided for @kitchen.
  ///
  /// In en, this message translates to:
  /// **'Kitchen Chef'**
  String get kitchen;

  /// No description provided for @b314surfaces.
  ///
  /// In en, this message translates to:
  /// **'Clean (glass) surfaces, including table'**
  String get b314surfaces;

  /// No description provided for @b315stove.
  ///
  /// In en, this message translates to:
  /// **'Clean stove and oven'**
  String get b315stove;

  /// No description provided for @b316fridge.
  ///
  /// In en, this message translates to:
  /// **'Empty and clean fridge'**
  String get b316fridge;

  /// No description provided for @b317cloths.
  ///
  /// In en, this message translates to:
  /// **'Wash cloths, towel and carpet'**
  String get b317cloths;

  /// No description provided for @vacuum.
  ///
  /// In en, this message translates to:
  /// **'Vacuumator'**
  String get vacuum;

  /// No description provided for @b418v_kitchen.
  ///
  /// In en, this message translates to:
  /// **'Vacuum kitchen'**
  String get b418v_kitchen;

  /// No description provided for @b419v_bath.
  ///
  /// In en, this message translates to:
  /// **'Vacuum bathroom'**
  String get b419v_bath;

  /// No description provided for @b420v_living.
  ///
  /// In en, this message translates to:
  /// **'Vacuum living room'**
  String get b420v_living;

  /// No description provided for @b421v_stairs.
  ///
  /// In en, this message translates to:
  /// **'Vacuum stairs'**
  String get b421v_stairs;

  /// No description provided for @b422v_corridor.
  ///
  /// In en, this message translates to:
  /// **'Vacuum corridor'**
  String get b422v_corridor;

  /// No description provided for @b423wipe.
  ///
  /// In en, this message translates to:
  /// **'Wipe floor'**
  String get b423wipe;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get logout;

  /// No description provided for @logout_t.
  ///
  /// In en, this message translates to:
  /// **'Logout from toban?'**
  String get logout_t;

  /// No description provided for @cw.
  ///
  /// In en, this message translates to:
  /// **'CW'**
  String get cw;

  /// No description provided for @n_title.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get n_title;

  /// No description provided for @n_text.
  ///
  /// In en, this message translates to:
  /// **'to finish your chores for the week.'**
  String get n_text;

  /// No description provided for @active.
  ///
  /// In en, this message translates to:
  /// **'Available to work'**
  String get active;

  /// No description provided for @noPrimaryRoles.
  ///
  /// In en, this message translates to:
  /// **'You are not available to work.'**
  String get noPrimaryRoles;

  /// No description provided for @noPrimaryRoles2.
  ///
  /// In en, this message translates to:
  /// **'No chores are assigned to you.'**
  String get noPrimaryRoles2;

  /// No description provided for @uname.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get uname;

  /// No description provided for @email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// No description provided for @pw.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get pw;

  /// No description provided for @login.
  ///
  /// In en, this message translates to:
  /// **'Login to toban'**
  String get login;

  /// No description provided for @login_b.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get login_b;

  /// No description provided for @signup.
  ///
  /// In en, this message translates to:
  /// **'Sign up to toban'**
  String get signup;

  /// No description provided for @signup_b.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get signup_b;

  /// No description provided for @noAccount.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account?'**
  String get noAccount;

  /// No description provided for @haveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get haveAccount;

  /// No description provided for @finAllTasks.
  ///
  /// In en, this message translates to:
  /// **'Finished all tasks'**
  String get finAllTasks;

  /// No description provided for @role_task_settings.
  ///
  /// In en, this message translates to:
  /// **'Role and Task Settings'**
  String get role_task_settings;

  /// No description provided for @algo_settings.
  ///
  /// In en, this message translates to:
  /// **'Role Assignment'**
  String get algo_settings;

  /// No description provided for @algo_rotating.
  ///
  /// In en, this message translates to:
  /// **'Weekly rotation'**
  String get algo_rotating;

  /// No description provided for @algo_rotating_desc.
  ///
  /// In en, this message translates to:
  /// **'Roles rotate each week so everyone takes turns'**
  String get algo_rotating_desc;

  /// No description provided for @algo_fixed.
  ///
  /// In en, this message translates to:
  /// **'Always static'**
  String get algo_fixed;

  /// No description provided for @algo_fixed_desc.
  ///
  /// In en, this message translates to:
  /// **'Same roles assigned to the same people every week'**
  String get algo_fixed_desc;

  /// No description provided for @algo_random.
  ///
  /// In en, this message translates to:
  /// **'Random (fair)'**
  String get algo_random;

  /// No description provided for @algo_random_desc.
  ///
  /// In en, this message translates to:
  /// **'Randomly shuffled each week, balanced over time'**
  String get algo_random_desc;

  /// No description provided for @no_tasks_yet.
  ///
  /// In en, this message translates to:
  /// **'No tasks yet'**
  String get no_tasks_yet;

  /// No description provided for @add_tasks_hint.
  ///
  /// In en, this message translates to:
  /// **'Add roles & chores in Settings'**
  String get add_tasks_hint;

  /// No description provided for @week_off.
  ///
  /// In en, this message translates to:
  /// **'{name} has the week off'**
  String week_off(String name);

  /// No description provided for @week_off_desc.
  ///
  /// In en, this message translates to:
  /// **'No chores this week. Time to relax!'**
  String get week_off_desc;

  /// No description provided for @no_roles_yet.
  ///
  /// In en, this message translates to:
  /// **'No roles yet'**
  String get no_roles_yet;

  /// No description provided for @add_roles_hint.
  ///
  /// In en, this message translates to:
  /// **'Tap + to add a role or chore'**
  String get add_roles_hint;

  /// No description provided for @add_role.
  ///
  /// In en, this message translates to:
  /// **'Add Role'**
  String get add_role;

  /// No description provided for @add_chore.
  ///
  /// In en, this message translates to:
  /// **'Add Chore'**
  String get add_chore;

  /// No description provided for @add_chore_to.
  ///
  /// In en, this message translates to:
  /// **'Add Chore to {role}'**
  String add_chore_to(String role);

  /// No description provided for @role_name.
  ///
  /// In en, this message translates to:
  /// **'Role Name'**
  String get role_name;

  /// No description provided for @chore_name.
  ///
  /// In en, this message translates to:
  /// **'Chore Name'**
  String get chore_name;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @delete_role.
  ///
  /// In en, this message translates to:
  /// **'Delete Role'**
  String get delete_role;

  /// No description provided for @delete_role_t.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{role}\"?'**
  String delete_role_t(String role);

  /// No description provided for @delete_role_desc.
  ///
  /// In en, this message translates to:
  /// **'This will also delete all chores in this role.'**
  String get delete_role_desc;

  /// No description provided for @delete_role_empty.
  ///
  /// In en, this message translates to:
  /// **'This role has no chores.'**
  String get delete_role_empty;

  /// No description provided for @no_chores_for_role.
  ///
  /// In en, this message translates to:
  /// **'No chores for this role'**
  String get no_chores_for_role;

  /// No description provided for @pick_role_icon.
  ///
  /// In en, this message translates to:
  /// **'Pick Role Icon'**
  String get pick_role_icon;

  /// No description provided for @pick_icon.
  ///
  /// In en, this message translates to:
  /// **'Pick an icon'**
  String get pick_icon;

  /// No description provided for @select_role.
  ///
  /// In en, this message translates to:
  /// **'Select Role'**
  String get select_role;

  /// No description provided for @role_exists.
  ///
  /// In en, this message translates to:
  /// **'A role with this name already exists.'**
  String get role_exists;

  /// No description provided for @chore_exists.
  ///
  /// In en, this message translates to:
  /// **'This chore already exists in this role.'**
  String get chore_exists;

  /// No description provided for @edit_role.
  ///
  /// In en, this message translates to:
  /// **'Edit Role'**
  String get edit_role;

  /// No description provided for @edit_chore.
  ///
  /// In en, this message translates to:
  /// **'Edit Chore'**
  String get edit_chore;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get name;

  /// No description provided for @picture_add.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get picture_add;

  /// No description provided for @picture_choose.
  ///
  /// In en, this message translates to:
  /// **'Change photo'**
  String get picture_choose;

  /// No description provided for @picture_remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get picture_remove;

  /// No description provided for @picture_unusable.
  ///
  /// In en, this message translates to:
  /// **'This picture cannot be used.'**
  String get picture_unusable;

  /// No description provided for @change_pw.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get change_pw;

  /// No description provided for @pw_current.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get pw_current;

  /// No description provided for @pw_new.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get pw_new;

  /// No description provided for @pw_repeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat new password'**
  String get pw_repeat;

  /// No description provided for @pw_wrong.
  ///
  /// In en, this message translates to:
  /// **'The current password is wrong.'**
  String get pw_wrong;

  /// No description provided for @pw_mismatch.
  ///
  /// In en, this message translates to:
  /// **'The passwords do not match.'**
  String get pw_mismatch;

  /// No description provided for @pw_other_devices.
  ///
  /// In en, this message translates to:
  /// **'You will be signed out on your other devices.'**
  String get pw_other_devices;

  /// No description provided for @linked_accounts.
  ///
  /// In en, this message translates to:
  /// **'Linked accounts'**
  String get linked_accounts;

  /// No description provided for @link.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get link;

  /// No description provided for @linked.
  ///
  /// In en, this message translates to:
  /// **'Linked'**
  String get linked;

  /// No description provided for @unlink.
  ///
  /// In en, this message translates to:
  /// **'Unlink'**
  String get unlink;

  /// No description provided for @unlink_t.
  ///
  /// In en, this message translates to:
  /// **'Unlink {provider}?'**
  String unlink_t(String provider);

  /// No description provided for @unlink_text.
  ///
  /// In en, this message translates to:
  /// **'You can then no longer sign in to this account with {provider}.'**
  String unlink_text(String provider);

  /// No description provided for @linked_elsewhere.
  ///
  /// In en, this message translates to:
  /// **'This account is already linked to another toban account.'**
  String get linked_elsewhere;

  /// No description provided for @passkeys.
  ///
  /// In en, this message translates to:
  /// **'Passkeys'**
  String get passkeys;

  /// No description provided for @passkey.
  ///
  /// In en, this message translates to:
  /// **'Passkey'**
  String get passkey;

  /// No description provided for @passkey_add.
  ///
  /// In en, this message translates to:
  /// **'Add a passkey'**
  String get passkey_add;

  /// No description provided for @passkey_desc.
  ///
  /// In en, this message translates to:
  /// **'Sign in with your face, your finger or your device\'s code.'**
  String get passkey_desc;

  /// No description provided for @passkey_added.
  ///
  /// In en, this message translates to:
  /// **'Added on {date}'**
  String passkey_added(String date);

  /// No description provided for @passkey_remove_t.
  ///
  /// In en, this message translates to:
  /// **'Remove this passkey?'**
  String get passkey_remove_t;

  /// No description provided for @passkey_remove_text.
  ///
  /// In en, this message translates to:
  /// **'You can then no longer sign in with it. Delete it on your device as well.'**
  String get passkey_remove_text;

  /// No description provided for @passkey_unknown.
  ///
  /// In en, this message translates to:
  /// **'This passkey does not belong to any toban account.'**
  String get passkey_unknown;

  /// No description provided for @passkey_exists.
  ///
  /// In en, this message translates to:
  /// **'This device already has a passkey for your account.'**
  String get passkey_exists;

  /// No description provided for @passkey_unsupported.
  ///
  /// In en, this message translates to:
  /// **'This device does not support passkeys.'**
  String get passkey_unsupported;

  /// No description provided for @passkey_sign_up.
  ///
  /// In en, this message translates to:
  /// **'Fill in your username and email address first. You don\'t need a password.'**
  String get passkey_sign_up;

  /// No description provided for @codes.
  ///
  /// In en, this message translates to:
  /// **'Two-factor codes'**
  String get codes;

  /// No description provided for @codes_desc.
  ///
  /// In en, this message translates to:
  /// **'When you sign in, also ask for a code from an authenticator app.'**
  String get codes_desc;

  /// No description provided for @codes_on.
  ///
  /// In en, this message translates to:
  /// **'Turned on'**
  String get codes_on;

  /// No description provided for @codes_set_up.
  ///
  /// In en, this message translates to:
  /// **'Set up'**
  String get codes_set_up;

  /// No description provided for @codes_off.
  ///
  /// In en, this message translates to:
  /// **'Turn off'**
  String get codes_off;

  /// No description provided for @codes_off_t.
  ///
  /// In en, this message translates to:
  /// **'Turn off two-factor codes?'**
  String get codes_off_t;

  /// No description provided for @codes_scan.
  ///
  /// In en, this message translates to:
  /// **'Scan this with your authenticator app, or copy the key into it. Then enter the code it shows.'**
  String get codes_scan;

  /// No description provided for @codes_open.
  ///
  /// In en, this message translates to:
  /// **'Open app'**
  String get codes_open;

  /// No description provided for @codes_no_app.
  ///
  /// In en, this message translates to:
  /// **'There is no authenticator app on this device.'**
  String get codes_no_app;

  /// No description provided for @codes_copy.
  ///
  /// In en, this message translates to:
  /// **'Copy key'**
  String get codes_copy;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @code.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get code;

  /// No description provided for @code_t.
  ///
  /// In en, this message translates to:
  /// **'Enter your code'**
  String get code_t;

  /// No description provided for @code_text.
  ///
  /// In en, this message translates to:
  /// **'Your authenticator app shows it.'**
  String get code_text;

  /// No description provided for @code_recovery.
  ///
  /// In en, this message translates to:
  /// **'Use a recovery code'**
  String get code_recovery;

  /// No description provided for @code_recovery_text.
  ///
  /// In en, this message translates to:
  /// **'Enter one of the recovery codes that you saved.'**
  String get code_recovery_text;

  /// No description provided for @recovery_codes.
  ///
  /// In en, this message translates to:
  /// **'Recovery codes'**
  String get recovery_codes;

  /// No description provided for @recovery_codes_text.
  ///
  /// In en, this message translates to:
  /// **'If you lose your authenticator app, you can sign in with one of these instead. Each works once. Save them now, they will not be shown again.'**
  String get recovery_codes_text;

  /// No description provided for @code_wrong.
  ///
  /// In en, this message translates to:
  /// **'This code is not right.'**
  String get code_wrong;

  /// No description provided for @code_wait.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong codes. Please wait a while and try again.'**
  String get code_wait;

  /// No description provided for @code_too_late.
  ///
  /// In en, this message translates to:
  /// **'That took too long. Please sign in again.'**
  String get code_too_late;

  /// No description provided for @privacy_policy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get privacy_policy;

  /// No description provided for @terms.
  ///
  /// In en, this message translates to:
  /// **'Terms of use'**
  String get terms;

  /// No description provided for @join_wg.
  ///
  /// In en, this message translates to:
  /// **'Join a shared apartment'**
  String get join_wg;

  /// No description provided for @invite_code.
  ///
  /// In en, this message translates to:
  /// **'Invite code'**
  String get invite_code;

  /// No description provided for @join.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get join;

  /// No description provided for @join_hint.
  ///
  /// In en, this message translates to:
  /// **'You need a code from somebody who lives there. They find it in their settings, under “Invite flatmates”.'**
  String get join_hint;

  /// No description provided for @join_t.
  ///
  /// In en, this message translates to:
  /// **'Join \"{name}\"?'**
  String join_t(String name);

  /// No description provided for @scan_qr.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code'**
  String get scan_qr;

  /// No description provided for @invite.
  ///
  /// In en, this message translates to:
  /// **'Invite flatmates'**
  String get invite;

  /// No description provided for @invite_text.
  ///
  /// In en, this message translates to:
  /// **'Let your flatmates scan this with the camera of their phone, or send them the link.'**
  String get invite_text;

  /// No description provided for @invite_until.
  ///
  /// In en, this message translates to:
  /// **'Valid until {date}'**
  String invite_until(String date);

  /// No description provided for @invite_copy.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get invite_copy;

  /// No description provided for @invite_link.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get invite_link;

  /// No description provided for @invite_new.
  ///
  /// In en, this message translates to:
  /// **'New code'**
  String get invite_new;

  /// No description provided for @invite_new_t.
  ///
  /// In en, this message translates to:
  /// **'Make a new code?'**
  String get invite_new_t;

  /// No description provided for @invite_new_text.
  ///
  /// In en, this message translates to:
  /// **'The old code and its link then stop working.'**
  String get invite_new_text;

  /// No description provided for @invite_invalid.
  ///
  /// In en, this message translates to:
  /// **'This code is not valid. Please ask for a new one.'**
  String get invite_invalid;

  /// No description provided for @invite_full.
  ///
  /// In en, this message translates to:
  /// **'Your shared apartment is full, nobody else can join.'**
  String get invite_full;

  /// No description provided for @invited.
  ///
  /// In en, this message translates to:
  /// **'You have an invite to a shared apartment. Log in or sign up to join it.'**
  String get invited;

  /// No description provided for @invited_app.
  ///
  /// In en, this message translates to:
  /// **'In the app, enter this code: {code}'**
  String invited_app(String code);

  /// No description provided for @invited_iphone.
  ///
  /// In en, this message translates to:
  /// **'Open in the iPhone app'**
  String get invited_iphone;

  /// No description provided for @invite_elsewhere.
  ///
  /// In en, this message translates to:
  /// **'You already live in a shared apartment. Leave it first to join another one.'**
  String get invite_elsewhere;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'el', 'en', 'ru', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'el':
      return AppLocalizationsEl();
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
