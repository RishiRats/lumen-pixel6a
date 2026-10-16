All notifications on one solid panel, opened by swiping up from the bottom-right. It reads bottom-up.

- Provide `notifications` newest first (each a `Notification`'s props), `dnd`, `onClear`.
- The newest notification sits at the bottom, nearest your thumb; older ones stack upwards and scroll. The title and count sit at the top.
- The bottom row holds the controls: Do not disturb `Switch` on the left, "Clear all" on the right.
- Empty state reads "No notifications". Swipe a card sideways or tap × to dismiss.
