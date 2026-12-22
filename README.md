<p align="center"><img src="docs/icon.png" width="160" alt="KidGuard app icon"></p>

# 👨‍👩‍👧‍👦 KidGuard

> Screen time, apps and location, agreed as a family. A native parental control app for iPhone, iPad and Mac: set the limits, see where everyone is, and let the kids earn their extra minutes.

[![Report Bug](https://img.shields.io/badge/Report-Bug-red)](https://github.com/VidiPT89/KidGuard/issues) [![Request Feature](https://img.shields.io/badge/Request-Feature-blue)](https://github.com/VidiPT89/KidGuard/issues) [![CI](https://github.com/VidiPT89/KidGuard/actions/workflows/ci.yml/badge.svg)](https://github.com/VidiPT89/KidGuard/actions/workflows/ci.yml)

<p align="center">
  <img src="docs/screenshots/parent-home.png" width="24%" alt="Parent home with one card per child">
  <img src="docs/screenshots/screen-time.png" width="24%" alt="Screen time limits and schedules">
  <img src="docs/screenshots/map.png" width="24%" alt="Family map with places">
  <img src="docs/screenshots/child-home.png" width="24%" alt="Child home with the time left today and missions">
</p>
<p align="center"><img src="docs/screenshots/mac-home.png" width="80%" alt="Parent home on the Mac in dark mode"></p>

## ✨ Features

- ✅ One app, two roles: a parent dashboard and a child mode, on iPhone, iPad and Mac
- ✅ A card per child: today's screen time, current state, battery and last known location, with Pause now and +15 min one tap away, and Pause everyone for dinner or family time
- ✅ Daily limits for each day of the week, and schedules for bedtime, school and study that run on the child's device even with no network
- ✅ Ready-made schedules, copying from one child to another, and a school holidays switch that rests school and study until the day you choose, and **Just for today** to move or skip one schedule for a single day
- ✅ Fair warnings: the child is told 15, 5 and 1 minute before the day's time ends, and 5 minutes before a group's limit or a schedule
- ✅ Honest changes: the parent sees when a new rule is still waiting for the child's device to confirm it
- ✅ App groups with a name, an icon and a colour, each one allowed, limited or blocked, plus apps that are always allowed
- ✅ Block for now: close a group for an hour, for the rest of the day or until a time you choose, and it opens again by itself
- ✅ Web filter on iPhone and iPad: limit adult content and keep your own lists of blocked and allowed sites
- ✅ A family map with every child, the accuracy and the time of the reading, and a button to ask for a fresh location
- ✅ Places such as Home and School with an adjustable radius, and alerts when a child arrives or leaves
- ✅ The day's route as a timeline, kept for 30 days, 7 days or not at all
- ✅ Missions: tasks set by the parent that pay extra minutes once approved, done once or repeated every day, on school days or on the days you pick
- ✅ Requests: the child says how much time and for what, and can cancel; the parent answers in one tap, or straight from the alert with +15 min, +30 min or Decline
- ✅ Shortcuts and Siri: **Time left**, **Give extra time**, **Pause everyone** and **Resume everyone**, on iPhone, iPad and Mac. Giving time and pausing only work on a parent's device, unlocked
- ✅ Alerts that lead somewhere: tapping one opens the request, the map or the missions of that child
- ✅ Talk about a rule: the child says in their own words what is not working, and the parent replies
- ✅ Check-in and a press-and-hold SOS that sends the location with a priority alert, next to trusted contacts the child can call
- ✅ Another parent, with their own iCloud account, can join the family once its creator confirms them
- ✅ A block screen in the app's own colours that says why and offers to ask for more time
- ✅ A child's MacBook is covered too: time per app group, limits, schedules and blocked apps, with a warning to the parent if protection stops
- ✅ Activity timeline and a weekly report with the trend against the week before and the day summed up in a sentence, with time by group and by device
- ✅ Rules in a file: keep a copy or use them for another child, with no names, places or use inside
- ✅ The child's day as a strip, with what is on now and what comes next
- ✅ Help and the state of this device's permissions in Settings
- ✅ A note on Home when a device in the family still runs an older KidGuard, which could undo newer kinds of changes when it saves
- ✅ Nothing hidden: the child always sees what is shared, and the app never reads messages, records calls, captures the screen or listens to the microphone
- ✅ Parent PIN with optional Face ID or Touch ID
- ✅ Menu bar companion on the Mac and widgets with the time left, plus Lock Screen widgets on iPhone and iPad (time left for the child, requests waiting for the parent)
- ✅ Demo mode with a sample family, clearly labelled, to explore the app before pairing a device
- ✅ A short opening presentation, then straight into the app
- ✅ Runtime language switch: Português (PT-PT) and English, independent of the system language
- ✅ Dark mode, Light mode and System mode
- ✅ Colour identity taken from [ividi.dev](https://ividi.dev/): burnt orange, amber and near-black
- ✅ VoiceOver labels, Dynamic Type, keyboard navigation on the Mac and Reduce Motion support
- ✅ Family data stays in the family's iCloud: no accounts with the developer, no ads and no analytics

## 🛠️ Tech Stack

| Category     | Technology                                                        |
| ------------ | ----------------------------------------------------------------- |
| Language     | Swift                                                             |
| UI           | SwiftUI, Canvas, Swift Charts and MapKit                          |
| Screen time  | FamilyControls, ManagedSettings and DeviceActivity (iOS, iPadOS)  |
| Mac agent    | NSWorkspace and a full-screen block window                        |
| Location     | CoreLocation, with significant changes, visits and geofences      |
| Sync         | CloudKit (CKSyncEngine), private database, family zone            |
| Architecture | Observation, with a UI-free rule engine                           |
| Storage      | JSON files in the App Group container, PIN in the Keychain        |
| Project      | XcodeGen                                                          |
| Min. OS      | iOS 17.0, iPadOS 17.0 and macOS 14.0 (Sonoma)                     |

## 🚀 Quick Start

### Prerequisites

- macOS with Xcode 26 or later
- A paid Apple Developer Program team to run the real controls: Family Controls and CloudKit are not available to free accounts. Without one, the app still builds and runs in Demo mode
- For the real controls on iPhone and iPad, the child must be part of the parent's Family Sharing group
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) only if you change `project.yml` (`brew install xcodegen`)

### Installation

```bash
git clone https://github.com/VidiPT89/KidGuard.git
cd KidGuard
open KidGuard.xcodeproj
```

Set your own team in `DEVELOPMENT_TEAM` in `project.yml` (then `xcodegen generate`) or under Signing & Capabilities, for the apps and their extensions. Select the `KidGuard` scheme for iPhone and iPad or `KidGuardMac` for the Mac, and run with `⌘R`.

## 📖 Usage

On first launch, choose **I'm a parent** or **This is my child's device**, or look around in **Demo mode** first. As a parent, add a child and show the pairing code; on the child's device, scan it, approve the screen time permission and choose which apps belong to each group. From then on **Home** shows a card per child, **Screen Time** sets limits and schedules, **Apps** decides how each group is treated, **Map** shows where everyone is and manages places, **Missions** hands out tasks that pay minutes, and **Requests** collects what the children ask for.

In child mode, **Home** shows the time left today, what comes next and the day's missions. **Ask for more time** sends a request, **Check-in** tells the parents you arrived, and holding **SOS** for two seconds sends your location with an alert. **Talk about a rule** tells the parents that a rule is getting in the way. **What my parents see** lists exactly what is shared.

Some limits are worth knowing. On iPhone and iPad the apps of each group are chosen on the child's device, and usage per app is shown there; the parent sees the total and the time per group. Changes made by the parent reach the child's device when the system delivers them, usually within moments but not always at once, so every screen shows when it was last updated. On a Mac, protection is only solid when the child uses a standard macOS account, not an administrator one; the setup guide checks this. On a Mac, KidGuard has no web filter and is meant to be distributed outside the Mac App Store, because a sandboxed app cannot close other apps.

Another parent chooses **Join as another parent** on their own device and scans the code from **Settings > Other parents**. They can change rules and see what you see. Only the person who created the family can invite or remove adults, connect new devices and erase everything. Their SOS alerts arrive through background sync, so they can be late if KidGuard was force-closed.

Recent iOS versions can also give parents the real names of the apps in use, but only with an additional Apple entitlement and, for the public, only in some regions. KidGuard does not use it, so app names stay on the child's device.

**Settings** is where you choose Português (PT-PT) or English, Dark, Light or System appearance, notifications, the parent PIN, how long location history is kept, and open the [privacy policy](PRIVACY.md).

## 🔒 Privacy

Family data stays in the family's private iCloud and on its devices. There is no server of ours, no analytics and no ads. The [privacy policy](PRIVACY.md) says exactly what is kept, where and for how long. Please never post real names, locations or screenshots of a child in an issue; security problems go through [SECURITY.md](SECURITY.md).

**KidGuard is not an emergency service.** SOS alerts the parents and depends on the internet. In danger, call 112 or the local emergency number.

## 🧪 Testing

Run the core checks:

```bash
./scripts/test.sh
```

The checks cover time left and daily limits, schedules across midnight and clock changes, the minutes balance from missions, geofence entry and exit, the life of a request, conflict resolution, the PIN and its lockout, location history retention, warnings before time ends, school holidays, overlapping schedules, confirmation by the child's device, who may write rules, temporary blocks, extra time that runs past midnight, location history in events, rules files, schedules changed just for today, missions that repeat, and that every user-facing string exists in both languages.

Run the UI tests:

```bash
./scripts/ui-tests.sh KidGuard 'platform=iOS Simulator,name=iPhone 17 Pro'

./scripts/ui-tests.sh KidGuardMac 'platform=macOS'
```

They also run the system's accessibility audit on every main screen: touch areas, traits and descriptions on iPhone and iPad, and named controls on the Mac. The UI tests start the app with `-uiTesting`, and `-demo` for the sample family, which uses a clean, separate store in English and skips the opening presentation.

Build the apps:

```bash
xcodebuild -project KidGuard.xcodeproj -scheme KidGuard \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build

xcodebuild -project KidGuard.xcodeproj -scheme KidGuardMac \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

The real controls, background location and the Mac block window need signed builds and should be checked on physical devices. They have not all been confirmed yet; the open list is in [docs/manual-checks.md](docs/manual-checks.md).

## 📄 License

Distributed under the MIT License. See [LICENSE](LICENSE) for details.

## 👨‍💻 Author

**David Arsénio Martins**

🌐 Website: [ividi.dev](https://ividi.dev/)
🐙 GitHub: [@VidiPT89](https://github.com/VidiPT89/)

## 🤝 Contributing

Issues and feature requests are welcome on the [issues page](https://github.com/VidiPT89/KidGuard/issues).

---

<p align="center">Developed by <a href="https://ividi.dev/">David Arsénio Martins</a></p>
<p align="center">If you like this project, consider giving it a ⭐</p>
