/// <reference path="../pb_data/types.d.ts" />

// The name is always written in lowercase: toban. This is the one in the mails;
// a name somebody has set in the dashboard stays.

const rename = (from, to) => (app) => {
  const settings = app.settings();
  if (settings.meta.appName === from) settings.meta.appName = to;
  if (settings.meta.senderName === from) settings.meta.senderName = to;
  app.save(settings);
};

migrate(rename("Toban", "toban"), rename("toban", "Toban"));
