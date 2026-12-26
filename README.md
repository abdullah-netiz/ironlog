<div align="center">

<img src="docs/images/icon.png" width="96" alt="">

# IRONLOG

**Log your weight, food and training. See if you are on track.**

A private fitness tracker for Android and Linux. Works offline, no ads.

[![Release](https://img.shields.io/github/v/release/abdullah-netiz/ironlog?color=5c7f16)](https://github.com/abdullah-netiz/ironlog/releases/latest)
[![Platforms](https://img.shields.io/badge/platforms-Android%20%7C%20Linux-444)](#install)
[![Flutter](https://img.shields.io/badge/built%20with-Flutter-027DFD)](https://flutter.dev)
[![Licence](https://img.shields.io/badge/licence-MIT-444)](LICENSE)

[**Download**](https://github.com/abdullah-netiz/ironlog/releases/latest) ·
[Install](#install) ·
[How to use it](#how-to-use-it) ·
[Sync](#sync-your-phone-and-computer) ·
[Build it yourself](docs/BUILDING.md)

<img src="docs/images/desktop-dashboard.webp" alt="The dashboard on a computer: current weight on a scale from 60 to 70 kg, and a 90-day progress bar">

</div>

## What it does

You set a start weight, a target and a number of days. IRONLOG draws the line
between them and tells you whether your 7-day average is keeping up.

| Part | What you get |
|---|---|
| **Daily checklist** | Ticks itself as you log food, water, weight and workouts |
| **Weight** | 7-day average against your plan, so one bad reading does not mislead you |
| **Workouts** | Shows what you lifted last time while you type the exercise |
| **Nutrition** | Calories, protein, carbs, fat and water against your targets |
| **Calendar** | Every day of the plan, green when you did everything |
| **Analytics** | Weekly report, streaks and graphs |
| **Journal** | Energy, appetite and notes, saved as you type |
| **Sync** | Optional and encrypted, between your phone and computer |
| **Your data** | Back up to a file, or export to CSV, whenever you like |

<div align="center">
<img src="docs/images/phone-dashboard.webp" width="24%" alt="Dashboard on a phone">
<img src="docs/images/phone-log.webp" width="24%" alt="Today's checklist">
<img src="docs/images/phone-nutrition.webp" width="24%" alt="Food and water">
<img src="docs/images/phone-calendar.webp" width="24%" alt="Calendar of the plan">
</div>

<sub>The records in these pictures are examples.</sub>

## Install

Get the files from the [latest release](https://github.com/abdullah-netiz/ironlog/releases/latest).

### Android

Needs Android 7 or newer.

1. On your phone, download the file ending in **`.apk`** and open it.
2. Android asks whether to allow installs from your browser or file manager.
   Allow it, then tap **Install**.

Play Protect may warn that it does not know the app, because it is not from the
Play Store.

### Linux, without installing

Download the file ending in **`.AppImage`**, then:

```bash
chmod +x IRONLOG-*.AppImage
./IRONLOG-*.AppImage
```

### Linux, in your applications menu

Download the file ending in **`.tar.gz`**, then:

```bash
tar xzf ironlog-*-linux-x86_64.tar.gz
cd ironlog-*-linux-x86_64
./install.sh
```

No root access needed. To remove it, run `./install.sh --uninstall`; your
records stay.

IRONLOG is built and tested on Fedora 44. Other 64-bit distributions with GTK 3
and glibc 2.34 or newer should work too.

### Update

Install the new version over the old one. **On Android, do not uninstall first:**
that deletes your records.

## How to use it

**The first time,** check the start weight, target, dates and daily targets, then
press **Start this plan**.

**Then, every day:**

| When | What to do |
|---|---|
| **Morning** | On weigh-in days, weigh yourself before breakfast and enter it under **Log** |
| **After each meal** | **Add food** with its calories and protein. There is no food database, so check the packet |
| **When you drink** | Tap **+250 ml**, **+500 ml** or **+1 L** under **Nutrition** |
| **At the gym** | **Add workout**, then your exercises. On a day off, add one of the type **Rest** |
| **Evening** | Look at the checklist, and write a line in the journal |

**Once a week,** open **Analytics** and follow the 7-day average, not single
weigh-ins. You need 3 weigh-ins within a week before the app judges your pace.

**Good to know**

- Turn on reminders in **Settings**. Android shows them any time; Linux only
  while IRONLOG is open.
- Change targets, tasks and dates in **Settings**. That never deletes records.
- On a computer: <kbd>Ctrl</kbd>+<kbd>1</kbd> to <kbd>7</kbd> switch pages,
  <kbd>Ctrl</kbd>+<kbd>T</kbd> opens today, <kbd>Ctrl</kbd>+<kbd>L</kbd> logs weight.

## Sync your phone and computer

1. **On the first device:** **Settings → Set up sync → First device**. Choose an
   email and a password of at least 10 characters.
2. **On the other one:** **Settings → Set up sync → I already have an account**.
   On a new install, choose **Get records from my other device** instead.

Both keep working offline and catch up when they are online. If you changed the
same entry on both, the newest change is kept.

> [!IMPORTANT]
> Nobody can reset this password, because it also encrypts your records. Write
> it down. If you lose it, your records are still on your devices.

## Privacy

- Your records live on your device. Without sync, nothing is ever sent.
- With sync, they are encrypted before they leave it. The server can see your
  email address and when records change, but not what is in them.
- No ads, no tracking, no analytics.

## Backups

Save one now and then with **Settings → Save backup**. Sync is not a backup: a
record you delete by mistake is deleted on every device.

## Questions

<details>
<summary><b>Why does it say "Not enough weigh-ins yet"?</b></summary>

Body weight moves by up to a kilogram a day with food and water. The app waits
for 3 weigh-ins within 7 days before it compares you with your plan.
</details>

<details>
<summary><b>Why did my day count as missed when I was resting?</b></summary>

Add a workout of the type **Rest**. That day then does not expect training.
</details>

<details>
<summary><b>Where are my records on Linux?</b></summary>

In `~/.local/share/app.ironlog/`.
</details>

<details>
<summary><b>Is there a version for iPhone, Windows or Mac?</b></summary>

No, only Android and Linux.
</details>

## For developers

Built with Flutter, SQLite, Riverpod and GoRouter.
[docs/BUILDING.md](docs/BUILDING.md) covers building, testing and using your own
Firebase project for sync. Changes are listed in [CHANGELOG.md](CHANGELOG.md).

Found a problem? [Open an issue](https://github.com/abdullah-netiz/ironlog/issues).

## Licence

[MIT](LICENSE). The bundled Archivo typeface is under the
[SIL Open Font License](assets/fonts/OFL.txt).
