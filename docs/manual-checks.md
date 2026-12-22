# Manual checks

What automated tests and the simulator cannot prove. Nothing on this list has been confirmed yet unless it is ticked.

You need a paid Apple Developer team, a parent device, a child's iPhone or iPad in the same Family Sharing group, and a Mac with a standard account for the child. The parent and the child use different Apple Accounts.

## Before the first signed build

- [ ] Set `DEVELOPMENT_TEAM` in `project.yml`, run `xcodegen generate` and let Xcode register the identifiers
- [ ] Create the App Group and the iCloud container used in the entitlement files
- [ ] Ask Apple for the Family Controls distribution entitlement, for the app **and** each Screen Time extension (development builds work without it)
- [ ] Before distributing, deploy the CloudKit schema to production, with a queryable index on `recordName` for the `Alert` type
- [ ] Sign the Mac app with Developer ID and notarise it

## Pairing and sync

- [ ] The QR code opens the invitation on the child's device, by scanner and by link
- [ ] A wrong code is refused, and the device only connects after the parent confirms it with the PIN
- [ ] A new limit reaches the child's device; one made with no network arrives later
- [ ] A disconnected device lifts its rules, erases the family and leaves the iCloud share
- [ ] A device that was off when disconnected loses its access after ten minutes, at the parent's next sync
- [ ] A child who leaves the share in the iCloud settings keeps the rules until a parent types the PIN, and the parent is warned
- [ ] On systems before iOS 26 and macOS 26 the invitation link is not single use: check that a stranger with the link still cannot be approved without the PIN
- [ ] **Erase all family data** removes the zone from iCloud

## iPhone and iPad

- [ ] The Family Controls approval appears and is respected after a restart
- [ ] The app picker opens for each group, and the choice survives a relaunch
- [ ] Daily limit, group limit, schedule and pause raise the shield with the KidGuard look, with the app closed and in airplane mode
- [ ] A bedtime across midnight starts and ends on time
- [ ] The shield's second button leads to the request
- [ ] Extra minutes lift the shield and it returns afterwards
- [ ] The web filter blocks and allows the listed sites
- [ ] The app use report shows the time per app on the child's device
- [ ] Deleting KidGuard needs the approval of a parent

## Location

- [ ] The "always" permission is asked for in two steps, after the explanation
- [ ] Arrival and departure alerts reach the parent with the child's app closed
- [ ] **Ask for location now** brings a fresh reading
- [ ] Battery use over a normal day is acceptable

## The child's Mac

- [ ] The account check tells standard and administrator accounts apart
- [ ] KidGuard starts with the session
- [ ] The block window covers every screen, full-screen apps and Spaces, and stays above the Dock
- [ ] Allowed apps can still be opened from the block window
- [ ] A blocked app closes and the note explains why
- [ ] Quitting asks for the parent PIN, but logging out and shutting down work
- [ ] The parent gets "Protection interrupted" when KidGuard stops

## Notifications

- [ ] An SOS arrives as a visible alert with the parent's app closed
- [ ] Requests, answers and missions arrive on both sides
- [ ] Turning a topic off silences only that topic

## Accessibility

- [ ] A full pass with VoiceOver on each platform
- [ ] The largest Dynamic Type sizes
- [ ] Reduce Motion

## Warnings and confirmations

- [ ] On iPhone and iPad, the child is told 15, 5 and 1 minute before the daily limit, with KidGuard closed
- [ ] On iPhone and iPad, the child is told 5 minutes before a group's limit and before a schedule starts
- [ ] The same warnings appear on a child's Mac
- [ ] After a rule changes, the parent sees "Waiting for the device to confirm" and it goes away once the child's device applies it
- [ ] With school holidays on, school and study do not block and bedtime still does
- [ ] Turning location off on the child's device shows on the parent's map

## Another parent

You need a third Apple Account, not used by any child's device.

- [ ] The other parent joins with the code, and sees nothing to manage until the family's creator confirms them with the PIN
- [ ] A rule changed by the other parent reaches the child's device
- [ ] A child's iCloud account cannot be confirmed as a parent
- [ ] After being removed, the other parent's device forgets the family and later changes of theirs do not count
- [ ] A child's device connected after that removal still gets every rule
- [ ] An SOS and a request reach the other parent with KidGuard in the background

## Blocks, contacts and files

- [ ] On iPhone and iPad, a group blocked for an hour closes, and opens again on time with KidGuard closed
- [ ] The same on a child's Mac
- [ ] Extra time approved for a blocked group opens it
- [ ] Calling a trusted contact works from an iPhone, and through FaceTime from an iPad or a Mac
- [ ] A rules file saved on one device opens on another

## Alerts, the Mac and edge cases

- [ ] Tapping a request alert opens Requests, an SOS or arrival alert opens the map on that child, and a mission alert opens Missions
- [ ] **Give 15 min**, **Give 30 min** and **Decline** under a request alert answer it with KidGuard closed, and only once the phone is unlocked
- [ ] An SOS sent with no network says it will go when there is one, and arrives once the child's device is back online
- [ ] On iPhone and iPad, the daily limit is reached when no app group was chosen at all (the total counts every app)
- [ ] A group with more than 50 apps, blocked, shields every one of them
- [ ] Extra time given at 23:50 during bedtime lasts until 00:20, on the child's device too
- [ ] Two grants running at once: when the first ends, the second still ends on time
- [ ] A category marked always allowed: during bedtime only its individually chosen apps stay open (the system's downtime only takes apps)
- [ ] On a child's Mac, a film watched without touching the keyboard counts as use
- [ ] On a child's Mac, cancelling a log out (for example with an unsaved document) brings protection back within five minutes, and quitting needs the PIN again
- [ ] On a child's Mac, Force Quit is disabled while the block screen is up; quitting KidGuard from Activity Monitor is still possible, and the parent gets "Protection interrupted"
- [ ] On a child's Mac, `security delete-generic-password` cannot reset the count of wrong PIN tries (signed build only)
- [ ] Signing in with another Apple Account on a child's device keeps the rules and stops syncing, the parent sees it as interrupted, and signing back in with the first account resumes
- [ ] A parent refusing a device sends the child's device back to the code screen with a message
