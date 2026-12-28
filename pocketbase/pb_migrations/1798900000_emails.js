/// <reference path="../pb_data/types.d.ts" />

// The emails in the look of the app, in English and German: there is only one
// template for everybody. The colours are those of lib/utils/brand_colors.dart.
// Styles are on the elements because many mail apps ignore all others.
//
// The user's name is left out on purpose. Anybody can sign up with somebody
// else's address, and could send them a message in it.

migrate((app) => {
  const text = (content, style = "") =>
    `<p style="margin:0 0 16px;font-size:16px;line-height:1.5;color:#231a14;${style}">${content}</p>`;
  const title = (content) =>
    `<h1 style="margin:0 0 12px;font-size:22px;line-height:1.3;color:#231a14">${content}</h1>`;
  const button = (label, href) =>
    `<p style="margin:24px 0"><a href="${href}" target="_blank" rel="noopener" style="display:inline-block;padding:12px 28px;border-radius:24px;background:#c2343a;color:#ffffff;font-size:16px;font-weight:bold;line-height:1.5;text-decoration:none">${label}</a></p>`;
  const small = (content) => text(content, "font-size:14px;color:#57483d;");
  const info = `<p style="margin:0 0 16px;padding:12px 16px;border-radius:12px;background:#fbe0bd;font-size:15px;line-height:1.5;color:#43301f">{ALERT_INFO}</p>`;

  const page = (english, german) => `
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#fffaf3">
<tr><td align="center" style="padding:32px 12px">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:480px;font-family:-apple-system,'Segoe UI',Roboto,Helvetica,Arial,sans-serif">
<tr><td align="center" style="padding:0 0 24px"><img src="{APP_URL}/icons/Icon-192.png" width="88" height="88" alt="toban" style="display:block;border:0"></td></tr>
<tr><td lang="en" style="padding:28px 24px 12px;border-radius:20px;background:#fcf2e5">${english}</td></tr>
<tr><td height="16" style="height:16px;font-size:0;line-height:0">&nbsp;</td></tr>
<tr><td lang="de" style="padding:28px 24px 12px;border-radius:20px;background:#fcf2e5">${german}</td></tr>
<tr><td align="center" style="padding:24px 0 0;font-size:13px;line-height:1.5;color:#57483d"><a href="{APP_URL}" style="color:#c2343a;text-decoration:none">toban</a></td></tr>
</table>
</td></tr>
</table>`;

  const users = app.findCollectionByNameOrId("users");

  const reset = "{APP_URL}/_/#/auth/confirm-password-reset/{TOKEN}";
  users.resetPasswordTemplate.subject = "Reset your toban password / Passwort zurücksetzen";
  users.resetPasswordTemplate.body = page(
    title("Forgot your password?")
      + text("No problem. Choose a new one here:")
      + button("Reset password", reset)
      + small("If you didn't ask for this, just ignore this email. Your password stays as it is."),
    title("Passwort vergessen?")
      + text("Kein Problem. Hier kannst du ein neues wählen:")
      + button("Passwort zurücksetzen", reset)
      + small("Falls du das nicht warst, ignoriere diese E-Mail einfach. Dein Passwort bleibt, wie es ist."),
  );

  users.authAlert.emailTemplate.subject = "New sign-in to toban / Neue Anmeldung bei toban";
  users.authAlert.emailTemplate.body = page(
    title("New sign-in")
      + text("Somebody signed in to your toban account from a new device:")
      + info
      + text("<strong>Was that you?</strong> Then there is nothing to do.")
      + text("<strong>If not,</strong> change your toban password right away. That signs out all other devices. If you sign in with Google or another provider, secure your account there too."),
    title("Neue Anmeldung")
      + text("Jemand hat sich von einem neuen Gerät bei deinem toban-Konto angemeldet:")
      + info
      + text("<strong>Warst du das?</strong> Dann musst du nichts tun.")
      + text("<strong>Falls nicht,</strong> ändere sofort dein toban-Passwort. Das meldet alle anderen Geräte ab. Wenn du dich mit Google oder einem anderen Anbieter anmeldest, sichere auch dein Konto dort."),
  );

  app.save(users);
}, () => {
  // Nothing depends on how the emails look, so they stay.
});
