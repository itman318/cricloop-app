# CricLoop for Android

The CricLoop app, made with Flutter. Its screens are its own: home, matches, ball by ball, scorecard, overs, squads, tables, knockout, teams, players, news, search and following. Scoring, tournaments and the account open inside the app from the site.

- **Data**: the site's own JSON, `/json/...` and `/data/{code}.app.json` (CricLoop website 1.4 or newer). No cricket provider's key is in the app.
- **Address**: `site.properties` (`site=https://cricloop.com`). Empty: the app asks once, for testing.
- **Build**: every push to `main` checks the code, draws every screen (artifact `checks`) and builds an APK (Releases) and an AAB for Google Play (artifact `apk`).
- **Key**: `android/app/test.keystore` is public and signs test builds only. The store version needs its own private key, which never goes into this repository.
- **Demo**: run the workflow by hand with `demo` on. That app opens without a website on made-up matches (`demo/sample.json`, `lib/demo.dart`), is called CricLoop Demo and installs beside the real one.
