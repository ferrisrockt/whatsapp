// Copied into the Firefox profile on every start.

// Language of Firefox and WhatsApp Web: German
user_pref("intl.locale.requested", "de");
user_pref("intl.accept_languages", "de,en-US,en");

// No welcome pages, prompts or telemetry
user_pref("browser.aboutwelcome.enabled", false);
user_pref("browser.preonboarding.enabled", false);
user_pref("browser.startup.homepage_override.mstone", "ignore");
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("datareporting.policy.dataSubmissionEnabled", false);
user_pref("datareporting.healthreport.uploadEnabled", false);

// Look like a standalone app: userChrome.css hides the browser bars, and the
// desktop draws a regular title bar instead.
user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);
user_pref("browser.tabs.inTitlebar", 0);

// Always start straight into WhatsApp, even after a crash
user_pref("browser.startup.page", 0);
user_pref("browser.sessionstore.resume_from_crash", false);
user_pref("toolkit.startup.max_resumed_crashes", -1);

// Downloads go to the shared folder
user_pref("browser.download.folderList", 2);
user_pref("browser.download.dir", "/home/app/Downloads");
user_pref("browser.download.useDownloadDir", true);
