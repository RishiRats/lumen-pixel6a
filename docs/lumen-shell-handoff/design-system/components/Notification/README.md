One notification: app tag, time, title, body and up to two actions.

- Inside `NotificationPanel` it sits on `tile`. With `banner` it's its own `panel` card with `shadow-float`, rising in from the bottom-right corner, where the panel lives.
- Provide `app`, `time`, `title`, `body`, `urgency` (`normal` | `critical`), `actions`, `onDismiss`.
- Critical gets a 2px `danger` border AND the word "critical".
