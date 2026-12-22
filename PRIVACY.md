# Privacy Policy

KidGuard is a parental control app, so it handles personal data about children. This page says exactly which data, where it is kept and how to erase it.

## The short version

- The developer has no server and no access to your family's data.
- There are no analytics, no ads and no tracking.
- The child can always see what is shared, in **What my parents see**.

## What the app keeps

| Data | What for |
| --- | --- |
| Names, ages and colours of the children, as typed by the parent | To tell the family members apart |
| Limits, schedules, app groups, web lists and places | The rules agreed by the family |
| Location of the child's device: position, accuracy and time | The family map, the day's route and arrival alerts |
| Screen time: the total of the day and the time per app group | Limits, charts and the weekly report |
| Requests, missions, check-ins and SOS alerts | To show and answer them |
| Names of the other parents, and names and phone numbers of the trusted contacts, as typed | So the family knows who takes part, and the child can call for help |
| Device name, model, battery level, last sign of life, whether location is on and which version of the rules it applies | The child's card, the "protection interrupted" alert and knowing that a change arrived |
| On a child's Mac, the list of installed apps with their icons | So the parent can sort them into groups |

On iPhone and iPad, the apps chosen for each group and the time per app stay on the child's device. iOS does not reveal them to the parent through KidGuard.

KidGuard never reads messages, never logs calls or SMS, never captures the screen, never records sound, never logs keystrokes and never lists the pages visited.

## Where it is kept

- On the family's own devices.
- In the parent's private iCloud database, in a zone shared only with the people and devices the family invites. When another parent joins, that zone is also available to their iCloud account, and they see the same as the parent who invited them. The contents of each record use CloudKit's encrypted fields. What Apple does with iCloud data is covered by Apple's privacy policy.
- The parent PIN is never stored as typed. A salted digest of it is kept in the Keychain, and in the family's iCloud zone so that the child's devices can check it.

Maps are drawn by Apple Maps, which receives the area being viewed, under Apple's privacy policy.

The camera is used only to scan the pairing code; no picture is kept. Face ID and Touch ID are handled by the system, and KidGuard only learns whether they succeeded.

A rules file is only created when a parent asks for it, and is saved where they choose. It holds limits, schedules, group names and the web filter's lists, and no names of people, places or use. It is not encrypted.

## For how long

Location history is kept for 7 days unless the parent chooses 30 days or not at all in **Settings > Data and privacy**. With **Do not keep**, only the latest position stays, for one day at most. Arrivals, departures, check-ins and SOS alerts carry a position too, and they follow the same period. Choosing a shorter period, or erasing the history, asks for the parent PIN first.

## How to erase it

- **Location history:** Settings > Erase location history.
- **One device:** Settings > Children and devices > Disconnect. The device lifts its rules, erases the family's data and gives up its access. If it is off, the parent's device takes its access away the next time it syncs, ten minutes later or more.
- **Another parent:** Settings > Other parents > Remove. Their changes stop counting at once, and their access ends the same way as a device's.
- **A trusted contact:** Settings > Trusted contacts > Remove.
- **One child:** Settings > Children and devices > Remove.
- **Everything:** Settings > Erase all family data. This removes the family zone from iCloud and the data on that device. Only the parent who created the family can do it; the others can leave it.

On the child's device, **Disconnect this device** asks for the parent PIN and removes the family's data from it.

## Demo mode

Demo mode uses a made-up family. Nothing in it is real and nothing leaves the device.

## Questions

Open an issue at [github.com/VidiPT89/KidGuard/issues](https://github.com/VidiPT89/KidGuard/issues). Please do not include personal data in it.
