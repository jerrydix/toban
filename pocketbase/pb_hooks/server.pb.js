/// <reference path="../pb_data/types.d.ts" />

// What only matters on a real server. compose.yaml sets the variables used
// here; without them, as on a developer's computer, all of this stays off.

onBootstrap((e) => {
  e.next();
  const env = (name) => $os.getenv(name).trim();
  if (!env("APP_URL")) return;

  // Set at every start, so .env is the place to change these, not the
  // dashboard. Whoever locks themselves out with ADMIN_IPS gets back in there.
  const settings = e.app.settings();
  settings.meta.appURL = env("APP_URL");
  settings.superuserIPs = env("ADMIN_IPS").split(",").map((ip) => ip.trim()).filter(Boolean);

  // Every request comes from the proxy, which notes the visitor's address here.
  // Without this the limits below would count everybody as one visitor.
  settings.trustedProxy.headers = ["X-Forwarded-For"];
  settings.trustedProxy.useLeftmostIP = false;
  settings.rateLimits.enabled = true;

  settings.backups.cron = "0 2 * * *";
  settings.backups.cronMaxKeep = 14;

  // Left alone without a mail server, in case it was set in the dashboard.
  if (env("SMTP_HOST")) {
    settings.smtp.enabled = true;
    settings.smtp.host = env("SMTP_HOST");
    settings.smtp.port = parseInt(env("SMTP_PORT") || "587", 10);
    settings.smtp.username = env("SMTP_USERNAME");
    settings.smtp.password = env("SMTP_PASSWORD");
    // Encrypted from the start on 465. On other ports it is switched on after
    // connecting, if the mail server offers it.
    settings.smtp.tls = settings.smtp.port === 465;
  }
  e.app.save(settings);
});

// The web app, instead of --publicDir, which neither compresses the files nor
// tells browsers to ask for new ones after an update.
if ($os.getenv("WEB_DIR")) {
  routerAdd("GET", "/{path...}", $apis.static($os.dirFS($os.getenv("WEB_DIR")), false),
    (e) => {
      // The pages of the app have addresses of their own, like /settings/profile,
      // but no files. Unlike them, files have a dot in their name.
      const path = e.request.pathValue("path");
      if (/^(?!api\/|_\/)[^.]+$/.test(path)) e.request.setPathValue("path", "index.html");
      e.response.header().set("Cache-Control", "no-cache");
      return e.next();
    }, $apis.gzip());
}
