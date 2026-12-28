/// <reference path="../pb_data/types.d.ts" />

// The app is called Toban now and has moved to an address of that name. Both
// are used in the mails. A name somebody has set in the dashboard stays, and so
// does the address of a real server, which server.pb.js takes from APP_URL.

const rename = (from, to) => (app) => {
  const settings = app.settings();
  if (settings.meta.appName === from.name) settings.meta.appName = to.name;
  if (settings.meta.senderName === from.name) settings.meta.senderName = to.name;
  if (!$os.getenv("APP_URL") && settings.meta.appURL === from.url) settings.meta.appURL = to.url;
  app.save(settings);
};

const chores = { name: "Chores", url: "https://chores.jeremydix.com" };
const toban = { name: "Toban", url: "https://toban.jeremydix.com" };
migrate(rename(chores, toban), rename(toban, chores));
