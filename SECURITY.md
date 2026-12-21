# Security

## Reporting a problem

Please use [private vulnerability reporting](https://github.com/VidiPT89/KidGuard/security/advisories/new) on GitHub, not a public issue. Describe what happens, the app version, the device and the steps to reproduce it.

Never include real data about a child: no names, locations, screenshots of a real family or pairing codes. Demo mode shows the same screens with invented people.

## Supported versions

Only the latest version on `main` gets fixes.

## What the app relies on

- Family data lives in the family's private iCloud database, with record contents in CloudKit encrypted fields. There is no server of our own
- The parent PIN is stored as a salted digest in the Keychain, with a growing wait after wrong attempts
- Pairing needs the child's device in hand, a one-time code and the approval of a parent
- Rules only count when iCloud says that they were written by the family's creator or by an adult the creator confirmed with the PIN
- On iPhone and iPad the limits are applied by Screen Time. On a Mac they are applied by the app itself, so they only hold when the child uses a standard account

KidGuard helps a family keep an agreement. It is not an emergency service and does not protect against someone with full control of the device.
