# Todoist for Omarchy

A native Omarchy bar widget that shows tasks due today and on each of the next seven days. Selecting a task opens it in the existing Todoist web-app window, or starts a new Todoist web-app window when needed.

## Requirements

- Omarchy 4.0 or newer.
- Todoist installed as an Omarchy web app.
- Python 3 and `wtype`, which are included with Omarchy.
- A Todoist API token from Todoist Settings > Integrations > Developer.

## Install

```bash
omarchy plugin add https://github.com/bvrcode/omarchy-plugin-todoist --enable
```

For a local checkout:

```bash
mkdir -p ~/.config/omarchy/plugins
cp -a "$PWD/." ~/.config/omarchy/plugins/bvr.todoist/
omarchy-shell shell rescanPlugins
omarchy plugin enable bvr.todoist
```

## Configure the API token

Open the widget and select the key button in the top-right corner. Paste the token into the masked API token field and select Save. The account view shows the Todoist user associated with the active token. The plugin stores the token outside the Omarchy shell configuration with user-only permissions.

You can also configure it from a terminal:

```bash
install -d -m 700 ~/.config/todoist
printf '%s\n' 'YOUR_API_TOKEN' > ~/.config/todoist/api-token
chmod 600 ~/.config/todoist/api-token
```

The `TODOIST_API_TOKEN` environment variable is also supported and takes precedence.

## Use

- Left click opens the task panel.
- Right or middle click opens Todoist.
- Arrow keys move through tasks, Enter opens one, `R` refreshes, and `O` opens Todoist.

The plugin refreshes when the shell starts, whenever the panel opens, after saving an API token, and on the configured polling interval. Press `R` while the panel is open to refresh manually. The polling interval defaults to five minutes and is configurable in Omarchy's bar widget settings.

## Development

```bash
omarchy plugin validate .
python3 -m unittest discover -s tests
node tests/model.test.js
```
