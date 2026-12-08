# Custom Keys

> **Bind your own commands to keyboard chords, without ever overriding an existing shortcut.**
> `ukey` checks every chord against nixlper, readline and your `~/.inputrc` before it accepts it.

> 🇫🇷 [Version française](fr/feature-custom-keys.md)

---

## Commands

| Command | Description |
|---|---|
| `ukey add CHORD 'COMMAND' [DESCRIPTION]` | Bind a chord to a command |
| `ukey rm CHORD` | Remove a custom binding |
| `ukey list` | Table of nixlper, custom and other `CTRL+X` bindings |
| `ukey free` | Letters and digits that are still free (`I`, `M` and `H` are left out: they are Tab, Enter and Backspace) |

---

## Chords

A chord is **one letter followed by one digit**, for example `F1`. Pressing it means:

1. hold `CTRL`, press `X`, then `F` (`CTRL+X CTRL+F`),
2. **release** `CTRL`,
3. press `1` (the numpad works too).

The digit is a separate key press because terminals have no distinct `CTRL+1`.

---

## Example

```bash
$ ukey add F1 'git status' 'short status'
$ ukey add F2 'ls -lt | head'
$ ukey add D1 'echo x'
ERROR ukey add: D1 is taken: CTRL+X+D is bound to nixlper (CTRL+X+D: Display bookmarks and jump to one)
$ ukey list
SOURCE   KEYS               WHAT
nixlper  CTRL+X+A           Open the command palette
...
custom   CTRL+X+F+1         [F1] short status — git status
$ ukey free
A: 0 1 2 3 4 5 6 7 8 9
...
```

Pressing the chord types the command and runs it, like the built-in shortcuts that need `read` or `fzf`.

---

## Never overrides

`ukey add` reads the live readline state (`bind -p`, `bind -s`, `bind -X`) and refuses a chord when:

- the chord itself is already bound,
- the letter alone (`CTRL+X CTRL+F`) is bound, because it would fire before the digit is pressed,
- a longer sequence starting with the chord is bound.

The message names who owns the existing binding: nixlper, one of your custom bindings, or readline/another tool.

---

## Where bindings are stored

Custom bindings live in `~/.config/nixlper/userkeys`, one `CHORD|description|command` line each, and are re-bound at
every login. If a binding added later (for example by a nixlper update) takes one of your chords, your entry is skipped
with an error message at login rather than overriding it: pick another chord with `ukey rm` and `ukey add`.

---

## Configuration

| Setting | Default | Description |
|---|---|---|
| `NIXLPER_UKEYS_FILE` | `~/.config/nixlper/userkeys` | Custom bindings file |
