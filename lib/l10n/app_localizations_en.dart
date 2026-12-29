// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get settings => 'Settings';

  @override
  String get dashboard => 'Tasks';

  @override
  String get overview => 'Overview';

  @override
  String get about => 'About';

  @override
  String get theme => 'Theme';

  @override
  String get language => 'Language';

  @override
  String get notEnable => 'Notifications';

  @override
  String get notInterval => 'Notification schedule';

  @override
  String get sys => 'System';

  @override
  String get dark => 'Dark';

  @override
  String get light => 'Light';

  @override
  String get monday => 'Once a week (Monday)';

  @override
  String get sunday => 'Once a week (Saturday)';

  @override
  String get twice => 'Twice a week';

  @override
  String get every => 'Every day (lmao)';

  @override
  String get info => 'Info';

  @override
  String get options => 'Options';

  @override
  String get confirm => 'Confirm';

  @override
  String get cancel => 'Cancel';

  @override
  String get friday => 'Once a week (Wednesday)';

  @override
  String get en => 'English';

  @override
  String get de => 'Deutsch';

  @override
  String get ru => 'Русский';

  @override
  String get el => 'Ελληνικά';

  @override
  String get zh => '中文（简体）';

  @override
  String get or => 'Or continue with';

  @override
  String get leave_wg => 'Leave shared apartment';

  @override
  String get leave_wg_t =>
      'Are you sure you want to leave the shared apartment?';

  @override
  String get wg_settings => 'Shared apartment options';

  @override
  String get forgot_pw => 'Forgot password?';

  @override
  String get reset_pw => 'Reset password';

  @override
  String get reset_pw_t =>
      'Enter your email address and receive a link to reset your password.';

  @override
  String get reset_pw_b => 'Send reset link';

  @override
  String get new_wg => 'Create new shared apartment';

  @override
  String get wg_name => 'Name';

  @override
  String get wg_use_template => 'Use chores template';

  @override
  String get wg_full => 'This WG is full, you cannot join.';

  @override
  String get something_wrong => 'Something went wrong. Please try again.';

  @override
  String get no_connection => 'No connection to the server.';

  @override
  String get not_saved =>
      'Not saved. Please check your connection and try again.';

  @override
  String get wrong_login => 'Wrong email address or password.';

  @override
  String get email_taken =>
      'There is already an account with this email address.';

  @override
  String get email_invalid => 'Please enter a valid email address.';

  @override
  String get password_short => 'The password needs at least 8 characters.';

  @override
  String get garbage => 'Garbage Master';

  @override
  String get g100plastic => 'Plastic waste';

  @override
  String get g101residual => 'Residual waste';

  @override
  String get g102organic => 'Organic waste';

  @override
  String get g103paper => 'Paper waste';

  @override
  String get g104glass => 'Glass waste';

  @override
  String get g105bottles => 'Return bottles';

  @override
  String get bathroom => 'Bathroom Master';

  @override
  String get b206mirrors => 'Clean mirrors';

  @override
  String get b207sink => 'Clean sink';

  @override
  String get b208bath => 'Clean bath';

  @override
  String get b209toilet => 'Clean toilet';

  @override
  String get b210dust => 'Wipe dust on shelf and surfaces';

  @override
  String get b211carpet => 'Change carpet';

  @override
  String get b212towel => 'Change towel';

  @override
  String get b213b_waste => 'Take out bathroom waste';

  @override
  String get kitchen => 'Kitchen Chef';

  @override
  String get b314surfaces => 'Clean (glass) surfaces, including table';

  @override
  String get b315stove => 'Clean stove and oven';

  @override
  String get b316fridge => 'Empty and clean fridge';

  @override
  String get b317cloths => 'Wash cloths, towel and carpet';

  @override
  String get vacuum => 'Vacuumator';

  @override
  String get b418v_kitchen => 'Vacuum kitchen';

  @override
  String get b419v_bath => 'Vacuum bathroom';

  @override
  String get b420v_living => 'Vacuum living room';

  @override
  String get b421v_stairs => 'Vacuum stairs';

  @override
  String get b422v_corridor => 'Vacuum corridor';

  @override
  String get b423wipe => 'Wipe floor';

  @override
  String get logout => 'Logout';

  @override
  String get logout_t => 'Logout from toban?';

  @override
  String get cw => 'CW';

  @override
  String get n_title => 'Reminder';

  @override
  String get n_text => 'to finish your chores for the week.';

  @override
  String get active => 'Available to work';

  @override
  String get noPrimaryRoles => 'You are not available to work.';

  @override
  String get noPrimaryRoles2 => 'No chores are assigned to you.';

  @override
  String get uname => 'Username';

  @override
  String get email => 'Email';

  @override
  String get pw => 'Password';

  @override
  String get login => 'Login to toban';

  @override
  String get login_b => 'Login';

  @override
  String get signup => 'Sign up to toban';

  @override
  String get signup_b => 'Sign up';

  @override
  String get noAccount => 'Don\'t have an account?';

  @override
  String get haveAccount => 'Already have an account?';

  @override
  String get finAllTasks => 'Finished all tasks';

  @override
  String get role_task_settings => 'Role and Task Settings';

  @override
  String get algo_settings => 'Role Assignment';

  @override
  String get algo_rotating => 'Weekly rotation';

  @override
  String get algo_rotating_desc =>
      'Roles rotate each week so everyone takes turns';

  @override
  String get algo_fixed => 'Always static';

  @override
  String get algo_fixed_desc =>
      'Same roles assigned to the same people every week';

  @override
  String get algo_random => 'Random (fair)';

  @override
  String get algo_random_desc =>
      'Randomly shuffled each week, balanced over time';

  @override
  String get no_tasks_yet => 'No tasks yet';

  @override
  String get add_tasks_hint => 'Add roles & chores in Settings';

  @override
  String week_off(String name) {
    return '$name has the week off';
  }

  @override
  String get week_off_desc => 'No chores this week. Time to relax!';

  @override
  String get no_roles_yet => 'No roles yet';

  @override
  String get add_roles_hint => 'Tap + to add a role or chore';

  @override
  String get add_role => 'Add Role';

  @override
  String get add_chore => 'Add Chore';

  @override
  String add_chore_to(String role) {
    return 'Add Chore to $role';
  }

  @override
  String get role_name => 'Role Name';

  @override
  String get chore_name => 'Chore Name';

  @override
  String get add => 'Add';

  @override
  String get delete => 'Delete';

  @override
  String get delete_role => 'Delete Role';

  @override
  String delete_role_t(String role) {
    return 'Delete \"$role\"?';
  }

  @override
  String get delete_role_desc =>
      'This will also delete all chores in this role.';

  @override
  String get delete_role_empty => 'This role has no chores.';

  @override
  String get no_chores_for_role => 'No chores for this role';

  @override
  String get pick_role_icon => 'Pick Role Icon';

  @override
  String get pick_icon => 'Pick an icon';

  @override
  String get select_role => 'Select Role';

  @override
  String get role_exists => 'A role with this name already exists.';

  @override
  String get chore_exists => 'This chore already exists in this role.';

  @override
  String get edit_role => 'Edit Role';

  @override
  String get edit_chore => 'Edit Chore';

  @override
  String get save => 'Save';

  @override
  String get profile => 'Profile';

  @override
  String get name => 'Name';

  @override
  String get picture_add => 'Add photo';

  @override
  String get picture_choose => 'Change photo';

  @override
  String get picture_remove => 'Remove';

  @override
  String get picture_unusable => 'This picture cannot be used.';

  @override
  String get change_pw => 'Change password';

  @override
  String get pw_current => 'Current password';

  @override
  String get pw_new => 'New password';

  @override
  String get pw_repeat => 'Repeat new password';

  @override
  String get pw_wrong => 'The current password is wrong.';

  @override
  String get pw_mismatch => 'The passwords do not match.';

  @override
  String get pw_other_devices =>
      'You will be signed out on your other devices.';

  @override
  String get linked_accounts => 'Linked accounts';

  @override
  String get link => 'Link';

  @override
  String get linked => 'Linked';

  @override
  String get unlink => 'Unlink';

  @override
  String unlink_t(String provider) {
    return 'Unlink $provider?';
  }

  @override
  String unlink_text(String provider) {
    return 'You can then no longer sign in to this account with $provider.';
  }

  @override
  String get linked_elsewhere =>
      'This account is already linked to another toban account.';

  @override
  String get passkeys => 'Passkeys';

  @override
  String get passkey => 'Passkey';

  @override
  String get passkey_add => 'Add a passkey';

  @override
  String get passkey_desc =>
      'Sign in with your face, your finger or your device\'s code.';

  @override
  String passkey_added(String date) {
    return 'Added on $date';
  }

  @override
  String get passkey_remove_t => 'Remove this passkey?';

  @override
  String get passkey_remove_text =>
      'You can then no longer sign in with it. Delete it on your device as well.';

  @override
  String get passkey_unknown =>
      'This passkey does not belong to any toban account.';

  @override
  String get passkey_exists =>
      'This device already has a passkey for your account.';

  @override
  String get passkey_unsupported => 'This device does not support passkeys.';

  @override
  String get passkey_sign_up =>
      'Fill in your username and email address first. You don\'t need a password.';

  @override
  String get codes => 'Two-factor codes';

  @override
  String get codes_desc =>
      'When you sign in, also ask for a code from an authenticator app.';

  @override
  String get codes_on => 'Turned on';

  @override
  String get codes_set_up => 'Set up';

  @override
  String get codes_off => 'Turn off';

  @override
  String get codes_off_t => 'Turn off two-factor codes?';

  @override
  String get codes_scan =>
      'Scan this with your authenticator app, or copy the key into it. Then enter the code it shows.';

  @override
  String get codes_open => 'Open app';

  @override
  String get codes_no_app => 'There is no authenticator app on this device.';

  @override
  String get codes_copy => 'Copy key';

  @override
  String get copy => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get done => 'Done';

  @override
  String get code => 'Code';

  @override
  String get code_t => 'Enter your code';

  @override
  String get code_text => 'Your authenticator app shows it.';

  @override
  String get code_recovery => 'Use a recovery code';

  @override
  String get code_recovery_text =>
      'Enter one of the recovery codes that you saved.';

  @override
  String get recovery_codes => 'Recovery codes';

  @override
  String get recovery_codes_text =>
      'If you lose your authenticator app, you can sign in with one of these instead. Each works once. Save them now, they will not be shown again.';

  @override
  String get code_wrong => 'This code is not right.';

  @override
  String get code_wait =>
      'Too many wrong codes. Please wait a while and try again.';

  @override
  String get code_too_late => 'That took too long. Please sign in again.';

  @override
  String get privacy_policy => 'Privacy policy';

  @override
  String get terms => 'Terms of use';

  @override
  String get join_wg => 'Join a shared apartment';

  @override
  String get invite_code => 'Invite code';

  @override
  String get join => 'Join';

  @override
  String get join_hint =>
      'You need a code from somebody who lives there. They find it in their settings, under “Invite flatmates”.';

  @override
  String join_t(String name) {
    return 'Join \"$name\"?';
  }

  @override
  String get scan_qr => 'Scan QR code';

  @override
  String get invite => 'Invite flatmates';

  @override
  String get invite_text =>
      'Let your flatmates scan this with the camera of their phone, or send them the link.';

  @override
  String invite_until(String date) {
    return 'Valid until $date';
  }

  @override
  String get invite_copy => 'Copy code';

  @override
  String get invite_link => 'Copy link';

  @override
  String get invite_new => 'New code';

  @override
  String get invite_new_t => 'Make a new code?';

  @override
  String get invite_new_text => 'The old code and its link then stop working.';

  @override
  String get invite_invalid =>
      'This code is not valid. Please ask for a new one.';

  @override
  String get invite_full =>
      'Your shared apartment is full, nobody else can join.';

  @override
  String get invited =>
      'You have an invite to a shared apartment. Log in or sign up to join it.';

  @override
  String invited_app(String code) {
    return 'In the app, enter this code: $code';
  }

  @override
  String get invited_iphone => 'Open in the iPhone app';

  @override
  String get invite_elsewhere =>
      'You already live in a shared apartment. Leave it first to join another one.';
}
