# Jig Screen

**See what your Claude Code agents are doing, from across the room.** Jig Screen is a free menu bar
app for macOS. When you walk away, it covers every display with a clock and a panel: which sessions
are blocked on you, which work, and which are done.

[![Four sessions run, the Mac goes idle, and the screen shows that one session needs you](docs/jig-screen.gif)](docs/jig-screen.mp4)

*The sessions are made up. The screen is the app itself. [See it sharper, as a video](docs/jig-screen.mp4).*

- **No setup.** It asks Claude Code for its own sessions, in the terminal and in the desktop app. There
  is no plugin to add and no hook to write.
- **Private.** It runs on your Mac and sends nothing anywhere. It reads tool names and times, never
  shows your messages, and changes nothing.
- **Free and open.** MIT, in Swift, with no outside packages.

The whole screen, with a question, a permission and a stalled session:

![The screen, from sample data](docs/screen.png)

With 12 agents at work, a project with one agent becomes a cell in a grid:

![The panel with 12 agents](docs/panel-12.png)

It is not a real screen saver. An app can't draw over the real one, and the old screen saver
plug-ins are too buggy on new versions of macOS. So Jig Screen watches the idle time itself, and
opens its own full-screen windows.

## Install

You need macOS 13 or newer, [Claude Code](https://code.claude.com) and the Command Line Tools
(`xcode-select --install`). You don't need Xcode.

```bash
brew install hammaridgeventures/tap/jig-screen
```

Start it now, and at every login:

```bash
brew services start jig-screen
```

Look for the small agent's head in the menu bar. Pick **Open Jig Screen** to see your own sessions.

Homebrew builds the app on your Mac from this code. That is why it opens with no warning from
macOS, though it is not notarized. A new Homebrew may ask you to trust the tap first:
`brew trust --formula hammaridgeventures/tap/jig-screen`.

### From the code

```bash
make install
```

That builds `Jig Screen.app`, copies it to `/Applications` and opens it. Use one way or the
other, not both: two copies are two icons.

## Set up macOS (do this once)

Open **System Settings**, then **Lock Screen**.

1. Set **Start Screen Saver when inactive** to **Never**. Jig Screen takes its place.
2. Keep **Turn display off when inactive**. Set it longer than Jig Screen's own time.
3. Keep **Require password after screen saver begins or display is turned off**.

**Jig Screen does not lock your Mac.** Any key or click closes it. The display sleep and the
password are your lock, so keep both.

A mouse move does not close the screen. It shows the pointer, so you can click what is on it:

- Click anywhere, or press any key, to close the screen.
- With Jig, click the **Blocked on you** list, or **Decisions**, to see what waits on you and answer it.
- With Jig, click a fleet worker to open its log in a window of its own.

## The menu

| Item | What it does |
| --- | --- |
| **Open Jig Screen** | Shows the screen at once, any time. |
| **What waits on you** | Opens the inbox: each question, with its answers as buttons. It shows with Jig 0.47.0 or newer. |
| **Start after** | How long the Mac is idle before the screen shows. 5 minutes at first. |
| **Data source** | Where the status comes from. The app picks one at the first start. See below. |
| **What is Jig?** | Opens Jig's page. It shows on a Mac with no Jig. |
| **Background** | A solid color, or a slideshow of your photos. |
| **Logo** | A picture to the left of the time. You pick the file: PNG, JPEG, SVG or PDF. None at first. |
| **Hot key** | A key that shows the screen from anywhere, and closes it. You pick it. None at first. |
| **Hot corner** | A corner of the display. Rest the pointer there and the screen shows. Off at first. |
| **Launch at login** | Starts Jig Screen when you log in. |

The screen does not show by itself while a video, a call or a presentation keeps the display
awake. The hot key and the hot corner show it anyway. Nothing shows over the lock screen.

### The menu bar icon

The icon is a small agent's head. While agents work, three dots move inside it, and a number
beside it says how many. A stalled agent is not counted. Hover to read the counts, with what
waits on you. With **Reduce motion** on in macOS, the dots stay still.

The app reads the status once a minute for the icon, also while the screen is away.

### The hot key and the hot corner

- **Hot key.** Pick **Hot key**, then **Set a hot key…**, and press the keys. It needs Control,
  Option or Command. It needs no Accessibility permission.
- **Hot corner.** macOS can't add an action to its own hot corners, so Jig Screen watches the
  pointer itself. Pick a corner that has no macOS hot corner on it (System Settings, Desktop &
  Dock, Hot Corners), or both will fire.

## The screen

- **Clock**, top left. Your logo sits to the left of the time when you pick one (**Logo** in the
  menu). It is as tall as the clock and keeps its shape. A picture that is filled to its corners gets
  round ones, as on an app icon. The app reads the file each time the screen opens, so keep it in place.
- **Three counts**, on top of the panel. They sort every session into one of three:
  - **Blocked** (red): a session that waits on you. It is at a question, a plan or a permission
    prompt. With Jig, also when its turn ended with an ask (🔴).
  - **Working** (blue): a session that is busy. With Jig, also one whose background work still runs (🔵).
  - **Done** (green): a session whose turn ended in the last 24 hours. It is your turn. With Jig, only
    one that is done and waits for you to archive it (🟢).
  - A count of zero is gray. So color on the panel always means something is there.
- **Blocked on you.** The three sessions that have waited longest: the session's name, its project, why
  it waits, and how long. With Jig, the question itself and the issue. With a photo background, the photos turn gray while anything waits on
  you, so the panel's colors stand out.
- **Working.** A project's name shows once. Under it is one row for each agent at work there: its
  task, and how long. A task on an issue starts with the issue's number. Each row is live:
  - **A pulse.** It pings about once a second when the agent called a tool in the last 30 seconds.
    It breathes slowly for up to 3 minutes (the agent thinks, or one long step runs). It sits
    still when the agent is quiet, and turns into a red ring when it is **stalled** (10 minutes).
  - **A strip of 12 bars.** The agent's tool calls in each of the last 12 minutes, newest on the right.
  - **What it does now:** "running a command", "editing files", "thinking", "background work".
  - The heading has the tool calls a minute across every agent.
- **Fleet workers** (with Jig) show under **Working** too, under their repo's name: Jig's background workers
  (`jig fleet`), which no session list shows. A ship (🚢) beside the time marks a worker's row,
  at every size. Each row has the worker's issue and its **last move**:
  the tool its Claude session called last, and how long ago. A worker with no move for 10 minutes
  is **stalled**, in red. A worker whose turn ended, and that waits on work it left running (a
  deploy), says "background work" and is never stalled. A worker that is picking or waiting for an
  issue has no row.
  Click a worker to see its log: the worker's own, then its Claude session's. The window reads
  them again every 5 seconds. With a status from another Mac, the log is not here: the window says
  what to run there.
- **Done.** The two sessions that finished last, one line each.
- **Footer.** The age of the data. With Jig, also three counts of the issues outside the sessions: **Decisions** (the issues that wait
  on you, in amber), **To do** (the issues an agent can take) and **Shipped today**.
  A count of failed items shows when there is one.
- **Room for it all.** The lists share the panel's height. The blocked list comes first:
  - An agent's row gets smaller as more agents work: two lines each (up to 5 agents), then one
    line each (up to 8). With more, a project with one agent becomes a cell in a grid of two
    columns, with no name above it. The panel shows 16 agents.
  - The done list gives way before the agents go to a grid. Its count stays on top.
- The blocked count breathes slowly while it is above zero. With **Reduce motion** on in macOS,
  nothing on the screen moves.
- The panel dims when the data is more than 2 minutes old.
- The clock and the panel move a few points every 3 minutes. That guards against burn-in.
- **A processor line**, along the bottom edge. It shows how busy this Mac is: empty is idle, the
  full width is every core full. Its color is the load too: green up to 30%, yellow at 60%, red from
  85%, with a soft glow. It reads this Mac's own processors every 2 seconds, with any data source.

## What waits on you

![The inbox, from the sample data](docs/inbox.png)

The inbox comes with [Jig](#with-jig). It is a small window with one card for each thing that waits on you.

- **A question** has its answers as buttons. The first one is Jig's pick. A press writes your answer
  on the GitHub issue at once, and an agent takes it from there.
- **Later** puts it off. **More** shows what each answer does, and takes your own words.
- **A session that stopped for you** has a button that opens it in the Claude app.
- **Decided for you** lists the picks Jig made without asking in the last 7 days. **Change** hands one
  back to an agent, with your words.

The cards come from the same status as the screen, so the two never differ. The buttons run Jig's own
tool on this Mac, also when the status comes from another Mac.

## Data source

| Source | Use it when |
| --- | --- |
| **Claude Code on this Mac** | You use Claude Code. This is the first pick on a Mac with no Jig. |
| **Jig on this Mac** | You use Jig. This is the first pick on a Mac with Jig. The app runs `jig status --json` itself. |
| **Sample data** | You want to see the screen with no agents running. |
| **Sample data, 12 agents** | You want to see the screen with a full house. |
| **A file…** | Something else writes a `status.json` on this Mac. |
| **A web address…** | Your agents run on another Mac. |

While the screen shows, the app reads the source every 15 seconds. While it is away, once a minute.

### Claude Code on this Mac

The app runs `claude agents --json`, Claude Code's own command for this. It lists the sessions in your
terminals, in the desktop app and in the background. A Claude Code that is too old for the command says
so on the panel: update it. It works with 2.1.346 and newer. An older one may work too.

Two more places add detail. The app only reads them:

- `~/.claude/sessions` and `~/.claude/jobs`: when a session's state last changed.
- The session's transcript, in `~/.claude/projects`: the names and the times of its tool calls. They
  draw the pulse and the strip. Nothing the session says is kept or shown.

Claude Code may change those files at any time. Then the panel still shows every session, with less detail.

The app finds `claude` by itself: in the usual places, inside the desktop app, or on your shell's PATH.
It also asks your shell, once at the start, if you moved Claude Code's folder (`CLAUDE_CONFIG_DIR`).
To see in a terminal what the app reads, run `jig-screen --status`.

Sessions in the cloud and on another computer are not on the list.

### With Jig

[Jig](https://hammaridge.gumroad.com/l/jig) is a paid Claude Code plugin that runs your GitHub issues as
a work queue for agents. Jig Screen is free and works without it. With Jig, the screen has more:

- each question that waits on you, in full, with its answers as buttons
- the counts of issues: decisions, to do, and shipped today
- the issue each agent works on
- fleet workers and their logs

![The screen with Jig, from sample data](docs/screen-jig.png)

**Jig on this Mac** needs Jig 0.14.1 or newer. It shows the repos on your queue band
(`band_repos` in `~/.claude/jig.json`).

### Agents on another Mac (for example a Mac mini, over Tailscale)

This needs Jig on the Mac that runs the agents, or a status file that you write yourself.

On the Mac that runs the agents, keep a status file fresh in a folder of its own:

```bash
~/.claude/jig/bin/jig status --json --every 30 --write ~/jig-status/status.json
```

Serve that folder to your tailnet only:

```bash
python3 -m http.server 8787 --bind "$(tailscale ip -4)" --directory ~/jig-status
```

On the Mac with the screen, pick **Data source**, then **A web address…**, and enter
`http://<the-mac's-tailnet-name>:8787/status.json`.

Serve a folder that holds the status file and nothing else. Never serve `~/.claude`: it holds keys.

Plain `http` works for a local name, an IP address and a `ts.net` name. Any other address needs `https`.

### The status file

Anything can write this file. Jig writes it with `jig status --json`. The sample is
[`mock/status.json`](mock/status.json).

```json
{
  "updatedAt": "2026-11-27T19:00:00Z",
  "items": [
    { "id": "acme/shop#208", "title": "Fix the cart total", "kind": "task", "state": "working",
      "agent": "shop", "issue": null, "startedAt": "2026-11-27T18:36:00Z", "waitingSince": null,
      "completedAt": null }
  ],
  "agents": [
    { "name": "shop", "currentItemId": "acme/shop#208", "lastHeartbeat": "2026-11-27T18:59:48Z",
      "activity": "Edit", "toolCalls": 212, "background": false }
  ]
}
```

- `kind`: `question`, `approval` or `task`.
- `state`: `queued`, `working`, `waiting_user`, `done` or `failed`.
- Every time is ISO 8601. A time that is not known is `null`, or left out.
- An item is a session when its id starts with `session:`, or when it is a `waiting_user` or
  `done` item that names an `agent`. Every other item is an issue.
  - A session's `waiting_user` item shows under **Blocked on you**. An issue's counts in **Decisions**.
  - A session's `done` item shows under **Done**. An issue's counts in **Shipped today**.
- An agent whose name is on a `waiting_user` item shows under **Blocked on you**, not under **Working**.
- An agent's project is its `name` without a number at its end: "shop" and "shop 2" are both in "shop".
  A fleet worker's project is its run's `repo`.
- `issue` is optional: the issue a session works on (`"acme/shop#208"`). The panel shows its number.
- `background` is optional. `true` means the session's turn ended and work it started still runs.
  The panel shows "background work", and never calls that agent stalled.
- `ask` is optional: the question on a waiting issue, as `jig ask` writes it. The inbox shows it.
- `reason` is optional: why a session waits, in a few words ("needs your permission"). It shows beside
  the project.
- `queue` is optional, at the top level. `false` says that no list of issues stands behind the sessions.
  The panel then leaves out the issue counts.
- `url` is optional: an issue's link. Only an `https` link opens.
- `decided` is optional: the picks made without asking. Without it, the app shows no inbox.
- `fleets` is optional: Jig's fleet runs (`jig fleet json`). Each worker has `slot`, `state`,
  `issue`, `since`, `lastMove`, `lastMoveAt`, `stuck`, `background`, `log` and `claudeLog`. An agent whose
  `fleet` is `{"run", "slot"}` is that worker's session: it shows once, as the worker.
  The app reads a log only inside `~/.claude/jig/fleet`, and only a `.log` file.
- `activity` and `toolCalls` are optional. `activity` is the name of the tool the agent called last
  (`""` while it thinks). `toolCalls` counts its tool calls so far: the app draws the strip from
  how much it grows. With neither, the pulse and the strip follow `lastHeartbeat` alone.

## Backgrounds

- **Solid color.** Four dark colors.
- **Photo slideshow.** Choose a folder. The app shows its photos in a random order, each with a
  slow pan and zoom (the Ken Burns effect) and a cross-fade. It reads the folders inside it too.

Over a photo, the clock and the panel sit on a dark, see-through card. White text on it passes
WCAG AA contrast (4.5 to 1) on a pure white photo.

To add a background, write a type that conforms to `SaverBackground` in
`Sources/JigScreen/Backgrounds/`, and list it in `Backgrounds.all`.

## Work on it

| Command | What it does |
| --- | --- |
| `make check` | Runs the checks for the status file and the panel's numbers. |
| `make snapshot` | Draws the pictures of the screen in `docs/` from the sample data, with no display needed. |
| `make film` | Makes the video in `docs/` from made-up sessions. It needs `ffmpeg` and Python's Pillow. |
| `make app` | Builds `build/Jig Screen.app`. |

The code is SwiftUI in an `NSHostingView`. It has no web view and no outside packages.

- `Sources/JigScreenCore` — the status file's shape, the reader for Claude Code's sessions, and what the
  panel shows from them. No UI.
- `Sources/JigScreen` — the app: the idle watch, the windows, the views, the menu.
- `Sources/jig-screen-check` — the checks, as a plain program.

A snapshot takes more options:

```bash
"$(swift build --show-bin-path)/JigScreen" --snapshot out.png --size 1440x900 --source status.json --photos ~/Pictures --clear --agents 12 --logo logo.png
```

`--source claude` draws your own sessions. `--no-queue` draws the sample as a Mac with no Jig shows it.

## Limits

- A permission prompt stays under **Blocked on you** until that session's next tool call.
- A session whose turn ended (🔴, 🔵, 🟢) needs Jig 0.15.0 or newer. With an older Jig, it is not on the panel.
- **Shipped today** counts by this Mac's day. The status file holds the last 24 hours.
- With Jig, a file or a web address, the strip starts empty when the app starts. It fills as the app
  watches. With Claude Code as the source, it is full at once.
- A session that runs one command for more than 10 minutes shows as stalled.
- With Claude Code as the source, a session whose turn ended shows as done, also when it left work running.
- Jig has no failed state yet, so **failed** is 0 with Jig's own data.
- The app is not notarized. A Mac that did not build it will refuse to open it. Homebrew and
  `make install` both build it on your Mac.

## License

MIT. See [LICENSE](LICENSE).
