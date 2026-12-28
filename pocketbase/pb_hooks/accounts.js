/// <reference path="../pb_data/types.d.ts" />

/** Says what is wrong with which field, the way PocketBase itself does. */
function valid(app, user) {
  try {
    app.validate(user);
  } catch (error) {
    throw new BadRequestError("Failed to save the account.", error.value ?? error);
  }
}

/** An account without a password, checked but not saved. */
function newUser(app, { name, email }, id) {
  const users = app.findCollectionByNameOrId("users");
  // Switched off in the dashboard.
  if (users.createRule === null) throw new ForbiddenError();
  const user = new Record(users);
  const address = `${email ?? ""}`.trim();
  user.id = id ?? $security.randomStringWithAlphabet(15, "abcdefghijklmnopqrstuvwxyz0123456789");
  user.setEmail(address);
  user.set("name", `${name ?? ""}`.trim() || address.split("@")[0] || "User");
  user.setRandomPassword();
  valid(app, user);
  // PocketBase would only notice when saving. By then there is a passkey.
  let taken = null;
  try {
    taken = app.findAuthRecordByEmail("users", address);
  } catch { /* free */ }
  if (taken) {
    throw new BadRequestError("Failed to save the account.", {
      email: new ValidationError("validation_not_unique", "Value must be unique."),
    });
  }
  return user;
}

/**
 * For when somebody shows that the address of an account is theirs, which nobody
 * had confirmed before. A stranger may have opened it, and must not get in with
 * the passkeys they have added. PocketBase sees to the password and providers.
 *
 * Codes stay: they open nothing, and are there to stop whoever got hold of a
 * mailbox or a Google account.
 */
function lockOutStrangers(app, user) {
  for (const passkey of app.findAllRecords("passkeys", $dbx.hashExp({ user: user.id }))) {
    app.delete(passkey);
  }
}

module.exports = { valid, newUser, lockOutStrangers };
