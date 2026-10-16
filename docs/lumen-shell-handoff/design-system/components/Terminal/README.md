A terminal that lives in the launcher's Run tab: output scrolls upwards, quick-command chips sit above the prompt, and the prompt is the bottom line.

- Provide `user` (prompt name, default "rishi"), `history` (`{cmd}` lines shown on open), `chips` (one-tap commands), `onRun(cmd)`.
- The prompt is `user@pixel ~ ❯` with the user and `❯` in `accent` and the path in `info`; errors print in `danger`. Output uses the `term` style.
- In this preview the commands are simulated (try `help`, `neofetch`, `ip`, `battery`, `clear`). On the phone it's a real pty running your shell, so anything works.
