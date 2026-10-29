# Privacy

Scrapbench is a text editor for one plain-text file. It keeps that file where
you choose (by default in your Documents folder, or inside the app's container
in the App Store build), daily backups and rescue copies in Application
Support, and your settings in the app's preferences. Nothing leaves your Mac
on its own.

The app sends text to a server only when you enter an API key for an AI
provider in Settings → AI and run a prompt transformer. Then the scrap or the
selection you transform goes to the provider you chose, under that provider's
privacy policy. The key is stored in the macOS Keychain and is never sent
anywhere else.

The author receives nothing: no analytics, no crash reports, no account, no
usage data. There is no server of ours.

The App Store build is the same app in the macOS sandbox. It has the same
behaviour and the same absence of data collection.

Questions: `sergey@nosenko.org`.
