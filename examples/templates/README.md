# Screen templates

Each file here makes one new screen of 12 buttons that type text. Edit a copy in any text editor, then import it on the phone: **••• → Import Backup… → Add to My Screens**.

Each button is one line:

```json
{"label": "Email", "color": "blue", "steps": [{"type": "text", "text": "you@example.com"}]},
```

- **`name`** (near the top) is the screen's title.
- **`label`** is the text on the button. Keep it short; 20 characters at most.
- **`color`** is one of `blue`, `teal`, `green`, `yellow`, `orange`, `red`, `pink`, `purple`, `gray`.
- **`text`** is what gets typed. It must be plain ASCII (no curly quotes, accents or emoji). Write `\"` for a double quote and `\\` for a backslash.
- To press Enter after the text, add a key step: `"steps": [{"type": "text", "text": "Hello"}, {"type": "key", "modifiers": [], "usage": 40}]`
- Every line except the last one in the list ends with a comma.

You can add or remove lines; 12 is just a starting point. See [`../sample-backup.json`](../sample-backup.json) for key and shortcut steps.
