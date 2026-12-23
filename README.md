# Seseragi

> Seseragi was developed under the working name `adhd_bujo`. Two files keep
> that name so nobody's data is lost (see "Naming" below).

A bullet-journal style planner designed for ADHD brains: quick capture, one
day at a time, and a gentle migrate-or-drop ritual instead of an ever-growing
pile of overdue tasks. Everything is stored on the device. There is no
account, no server and no network access.

## Features

- **Today** – one day's log at a time. Quick-add a task, event or note (a day
  or time in the text, like "call mum tomorrow at 3pm" or "dentist on fri
  9:30am", is understood and shown as a chip before you add it; tap its cross
  to keep the text exactly as typed), tap
  the bullet to mark it done, and use the previous/next arrows or the date
  picker to move between days. Swipe an entry right to mark it done (or open
  again) and left to drop it.
  - A day reads as a plan: entries with a time come first, in time order, then
    everything else. A new entry scrolls into view if it would be off screen.
  - Unfinished tasks from earlier days are listed at the top of today, each
    marked with where it came from ("From Friday"), so each one can be moved to
    today or dropped (or "Move all to today"). A task that had a scheduled time
    keeps its time of day when moved. Search results and collections say which
    day an entry is from, and entries show their collection.
  - Past days are a read-only record: migrated and dropped entries stay
    visible, after the open and done ones.
  - Dropping, deleting and moving to today show an **Undo** for a few seconds, and
    leaving an entry's edit screen with unsaved changes asks whether to save.
  - On a future day, quick-add *plans* the entry for that day. It shows up
    when the day arrives, not before.
  - An open entry's menu has **Move to another day…**, which moves that same
    entry to a later day (an entry with a scheduled time keeps its time of
    day). Unlike **Move to today** (bullet journal *migration*, which leaves a
    migrated marker on the original day), it leaves no copy behind.
- **Week** – the next seven days at a glance, starting today: each day lists
  its entries (timed ones first, in time order), with a plus to add something
  to that day and arrows to page through weeks. Tapping a day opens it on
  Today. Today, Timeline and Week share one selected day, so switching tabs
  stays on the day you were looking at.
- **Timeline** – a day grid for entries with a scheduled time and duration.
  Tap an empty slot to schedule something. Overlapping entries sit side by
  side, and on today a line marks the current time. The same day navigation
  as Today: arrows, a date picker, and jump-to-today.
  Above the grid, a *Not scheduled* list shows the day's open tasks that have
  no time yet (for today and future days); tap the clock on one to give it a
  slot. The grid scrolls to an entry you add or reschedule if it would
  otherwise be off screen.
  **Reminders:** anything with a time (task, event or note) sends a
  notification ahead of it, ten minutes by default. The bell on Timeline turns
  it off or sets how early (at the time, 5, 10, 15, 30 or 60 minutes). Done,
  dropped, moved or deleted entries cancel theirs, and the app asks for
  notification permission the first time you add something with a time.
- **Collections** – group entries. A *habit* collection creates its task for
  you on the days it runs (every day, or only the weekdays you choose, such as
  Mon · Wed · Fri; change them any time from the habit's page), shows a streak
  and a history grid, and can have a reminder on those days. Days it doesn't
  run neither count towards a streak nor break it, and show faded in the
  grid. A missed day is not back-filled; an unfinished habit task is dropped
  the next day.
  The pencil on a collection's page renames it, recolors it, or turns a habit
  into a plain list and back; renaming a habit renames its open daily task too,
  and turning one into a list stops the daily tasks and the reminder but keeps
  its entries.
- **First-run walkthrough** – a short, skippable four-page introduction shown
  once to someone opening an empty journal for the first time. People who
  already have data (an update, or data restored onto a new device) never see
  it. The help button on Collections shows it again.
- **Search** – text search with type filters.
- **Backup and restore** – the backup button on the Collections tab exports
  everything (entries, collections, habit reminder times) to a readable JSON
  file, and restores from one. Restoring replaces all current data, checks the
  file first, and asks for confirmation; a bad file changes nothing.
  Unless you switch it off on that screen, the app also saves a backup once a
  day (keeping the last 14) in a private `backups` folder next to its
  database, and always saves a copy of whatever a restore is
  about to replace, so a restore can be undone. These are listed on the same
  screen. They protect against mistakes inside the app, not against losing the
  device, so export a file now and then too.
  On Android the database, settings and these backups are also covered by
  Android Auto Backup (Google Drive, if the person has device backup on) and
  copied to a new phone during setup, so a new device gets the journal back
  without any steps (`android/app/src/main/res/xml/`). Nothing is sent by the
  app itself, and it keeps no network access.

Entries follow bullet-journal conventions: tasks (•), events (○) and notes
(–), each open, done, migrated or dropped.

## Platforms

The project has Flutter scaffolding for Android, iOS, Windows, macOS, Linux and
web. CI builds and boots it on Android and iOS, and it is developed and tried
by hand on Windows. Habit reminders are implemented for Android, iOS and
Windows (see below).

## Getting started

You need Flutter **3.47 or newer** (Dart 3.13+), because the UI uses
`package:material_ui`.

```bash
flutter pub get
flutter run
```

Run the tests and the analyzer before sending a change:

```bash
flutter test
flutter analyze
```

CI (GitHub Actions) runs analyze, tests and a debug build, then boots the app
on an Android emulator and an iOS simulator, on pushes and pull requests to
`master`.

## How it is built

- **State:** [Riverpod](https://riverpod.dev). Providers live in
  `lib/providers`.
- **Storage:** [drift](https://drift.simonbinder.eu) on SQLite, in
  `lib/data`. The database, `settings.json` and the automatic `backups/` all
  live in one data folder (see "Where the data lives" below).
- **UI:** `lib/ui`, one folder per screen (`rapid_log` is the Today tab).
- **Notifications:** `flutter_local_notifications`, behind a small
  `NotificationService` interface (`lib/services`) so tests use a fake.

### Changing the database schema

Existing users' data must survive an update, so schema changes need care:

1. Edit the tables in `lib/data/database.dart`, bump `schemaVersion`, and add
   a step to `onUpgrade` (for example `m.addColumn(...)`).
2. Regenerate the drift code and commit it:

   ```bash
   dart run build_runner build --delete-conflicting-outputs
   ```

3. Extend `test/migration_test.dart`: add the DDL of the version you are
   leaving and a case for it. The tests rebuild old database files, upgrade
   them, and check that data is kept and that the upgraded schema is identical
   to a fresh install's.

### Reminders

Habit reminders repeat at the time you pick, on the days the habit runs. (Reminders for
entries with a time are one-off notifications kept in step with the journal by
`EntryReminderSync`; their ids start at 1,000,000,000 so they never clash with
the habit ones.)

- **Android / iOS** use the platform's native daily repeat.
- **Windows** cannot repeat a notification, but scheduled toasts are handed to
  the OS and fire while the app is closed. The app queues the next 30 days at
  once and tops the window up whenever it starts, resumes, or passes
  midnight. If the app isn't opened for more than 30 days, reminders pause
  until its next launch.

### Daily housekeeping

Habit tasks are generated and reminders rescheduled at launch, when the app
returns to the foreground, and shortly after each midnight
(`DayRolloverRefresher`), so a day change doesn't need a restart.

## Project layout

```
lib/
  data/          drift tables, DAOs, repositories
  providers/     Riverpod providers
  services/      notifications and reminder scheduling
  ui/            screens: rapid_log (Today), timeline, collections,
                 edit_entry, search, plus shared widgets
  util/          date helpers, habit streak maths
test/            unit, repository, migration and widget tests
```

## Release signing

Release builds of the Android app are signed with an **upload key** that lives
only on your machine. Without one, `android/app/build.gradle.kts` falls back to
the debug key, so `flutter run --release` and CI still work, but that build
can't be uploaded to Google Play.

1. Generate the upload key (once, and back it up somewhere safe; keep it out of
   the repository):

   ```bash
   keytool -genkey -v -keystore ~/upload-keystore.jks -storetype JKS \
     -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. Create `android/key.properties` (git-ignored, as are `*.jks`):

   ```properties
   storePassword=<password you chose>
   keyPassword=<password you chose>
   keyAlias=upload
   storeFile=/absolute/path/to/upload-keystore.jks
   ```

   A relative `storeFile` is resolved against the `android/` folder.

3. Build the bundle Google Play wants:

   ```bash
   flutter build appbundle
   ```

   The result is `build/app/outputs/bundle/release/app-release.aab`.

Enrol in **Play App Signing** when you create the app in the Play Console:
Google keeps the real app signing key and re-signs what you upload, so the key
above is only an upload key. If it is ever lost or leaked, you can ask Play
support to reset it, which would not be possible if it were the app signing
key.

The application id `io.github.toastybun.seseragi` is permanent once the app is
published (see Naming), so be sure before the first upload.

## Windows development

`.claude/skills/run-seseragi` describes how to build, launch and drive the
Windows desktop app for manual checks.

## Naming

The app is called **Seseragi**, everywhere: the app title, launcher and window
names, notifications, backup file names (`seseragi_backup_YYYY-MM-DD.json`),
the Dart package (`seseragi`), and the executables (`seseragi.exe` on Windows,
`seseragi` on Linux, `Seseragi.app` on macOS).

Its identifier is **`io.github.toastybun.seseragi`**: the Android package and
application id, the iOS and macOS bundle id, the Linux application id, and (as
`io.github.toastybun`) the company name on Windows and macOS. Treat it as
permanent: it can't be changed once the app is published, and it replaced the
`com.example` placeholder, which Google Play rejects. Changing it makes
installs of an earlier build a different app to the device, so they have to be
uninstalled and don't carry their data across.

What still says `adhd_bujo`, and why:

- **The database file** (`adhd_bujo.sqlite`): renaming it would make the app
  look empty to anyone who already has data. It is never shown to users.
- **The backup format marker** (`"format": "adhd_bujo_backup"` inside backup
  files): so every backup ever made is still recognised, and new ones can be
  read by older versions.
- Your own checkout folder, if you cloned it under the old name; that is
  yours to rename.

## Where the data lives

| Platform | Folder |
| --- | --- |
| Android, iOS | the app's private documents folder (nothing else can see it) |
| Windows | `%APPDATA%\io.github.toastybun\Seseragi` |
| macOS | `~/Library/Application Support/io.github.toastybun.seseragi` |
| Linux | `~/.local/share/io.github.toastybun.seseragi` |

On Windows, macOS and Linux the "documents folder" is the person's own
Documents folder, so earlier builds left `adhd_bujo.sqlite`, `settings.json`
and a `backups` folder lying in it. On first launch the app now **copies** those
into its own folder (`lib/services/data_directory.dart`):

- It only copies. Nothing in Documents is deleted or changed, so the old files
  are a safety net you can remove yourself once you're happy.
- The database goes last, and its arrival means "done": an interrupted move
  starts over, a finished one is never repeated, and the app never overwrites
  data it has since written.
- If the copy can't be made, the app carries on in the old folder for that run
  and tries again next time.
- Only the app's own files are touched, never anything else in Documents.

