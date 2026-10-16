The lock screen: a big centred clock, notification counts, the fingerprint target, and torch and camera in the bottom corners.

- Provide `clock`, `date`, `weather`, `notifications` (`{app, count}` or `{app, text, urgency}`), `pinLength` (default 4), `onUnlock`. `mode` (`locked` | `pin`) and `digits` set the starting state.
- Privacy first: the lock screen shows only which apps have notifications and how many ("Messages · 2 new"), never their content.
- Bottom-up: notifications stack upwards from the fingerprint row. Touch the fingerprint ring (over the Pixel's under-display sensor) to unlock; tap it for the PIN pad, which rises from the bottom with 64px (`key-size`) keys. The fingerprint key on the pad goes back.
- Uses the lock picture from Settings when one is set, else the same wallpaper as home.
