# Jig Screen

[![Checks](https://github.com/HammaRidgeVentures/jig-ui-macos/actions/workflows/check.yml/badge.svg?branch=main)](https://github.com/HammaRidgeVentures/jig-ui-macos/actions/workflows/check.yml)

**See what your Claude Code agents are doing, from across the room.** Jig Screen is a free menu bar
app for macOS. When you walk away, it covers every display with a clock and a panel: which sessions
are blocked on you, which work, and which are done.

[![Four sessions run and the Mac goes idle. The screen comes up over your photos. One session needs you, and the photo turns gray](docs/jig-screen.webp)](docs/jig-screen.mp4)

*The sessions are made up. The clock and the panel are the app itself. [See it sharper, as a video](docs/jig-screen.mp4).*

```bash
brew install hammaridgeventures/tap/jig-screen && brew services start jig-screen
```

It builds in about a minute. [More on the install](#install), and [how to remove it](#uninstall).

- **No setup.** It asks Claude Code for its own sessions, in the terminal and in the desktop app. There
  is no plugin to add and no hook to write.
- **Private.** It runs on your Mac, sends nothing anywhere, and changes nothing. It shows each session's
  title and project, so people who walk by can read those. Turn on **Hide names** in the menu, and it
  shows "Session 1", "Session 2" in their place. It never shows your messages or your code.
- **Free and open.** MIT, in Swift, with no outside packages.

It starts with these four pictures. Pick a folder of your own photos, and add your logo by the clock:

![The screen over the four built-in pictures, with a place for your logo by the clock](docs/photos.jpg)

When a session needs you, the photo turns gray, so the red stands out. You answer, and the color comes back:

![The screen with a question, a permission and a stalled session, over a photo that turned gray](docs/screen.png)

Or pick the screensaver that moves: **Screensaver**, then **Flying workbenches**, in the menu. A flock of woodworking benches flies across the night, with a robot at work for each session:

[![Woodworking benches fly across a night sky, past the moon and the clouds. Robots plane and saw at four of them](docs/flying.webp)](docs/flying-workbenches.mp4)

*[Watch what a bench does when its session needs you or finishes](docs/flying-workbenches.mp4), in 16 seconds.*

With 12 agents at work, a project with one agent becomes a cell in a grid:

<img src="docs/panel-12.png" width="350" alt="The panel with 12 agents, from sample data">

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
No icon? A full menu bar can hide it. Run `jig-screen`, and the screen shows.

Homebrew builds the app on your Mac from this code, in about a minute. That is why it opens with no
warning from macOS, though it is not notarized.

If Homebrew refuses to load the formula from an untrusted tap, run this, then install again:

```bash
brew trust --formula hammaridgeventures/tap/jig-screen
```

### From the code

```bash
git clone https://github.com/HammaRidgeVentures/jig-ui-macos.git
cd jig-ui-macos
make install
```

That builds `Jig Screen.app`, copies it to `/Applications` and opens it. Use one way or the
other, not both. Only one copy runs at a time.

### Update

```bash
brew upgrade jig-screen
brew services restart jig-screen
```

From the code: `git pull`, then `make install`.

### Uninstall

```bash
brew services stop jig-screen
brew uninstall jig-screen
```

From the code: turn off **Launch at login**, quit the app, and move `Jig Screen.app` from `/Applications`
to the Trash. Then turn the macOS screen saver on again.

Turned on **Plan limits**? Turn it off first, so your own status line is back.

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
- With Jig, click **To do**, or a project's to-do count, to start on those issues. A new session opens in
  that project in the Claude app, with `/jig:next` typed in for that many issues. Nothing starts until
  you press Enter. It needs the Jig release after 0.50.1.
- With no Jig, one small line under the blocked list says what Jig adds. A click on it opens Jig's page.

## The menu

| Item | What it does |
| --- | --- |
| **Open Jig Screen** | Shows the screen at once, any time. |
| **What waits on you** | Opens the inbox: each question, with its answers as buttons. It shows with Jig 0.47.0 or newer. |
| **Start after** | How long the Mac is idle before the screen shows. 5 minutes at first. |
| **Data source** | Where the status comes from. The app picks one at the first start. See below. |
| **What is Jig?** | Opens Jig's page. It shows on a Mac with no Jig. |
| **Jig line on the screen** | The small line under the blocked list that says what Jig adds. Turn it off here. It shows on a Mac with no Jig. |
| **Plan limits** | Shows how much of Claude's 5-hour and weekly limits you used. Off at first. See [Plan limits](#plan-limits). |
| **Hide names** | Keeps session titles, projects, questions, issue numbers and computer names off the screen. Each session is "Session 1", "Session 2"; its state, what it does now and its time stay, and so do the counts. The flying workbenches leave out the project under each bench. A click on the screen opens no question and no log; the menu bar still opens the inbox. Off at first. |
| **Sound** | Plays one of the Mac's alert sounds when a session starts to wait on you while the screen shows. A session that waited before the screen came up plays nothing, and so does a finished one. Once a minute at most. It follows the Mac's volume; a Focus mode does not silence it, because reading Focus needs a permission. Picking a sound plays it once. Off at first. |
| **Screensaver** | What the screen shows behind the clock and the panel: the flying workbenches, the built-in pictures, your own photos, or a plain color. |
| **Logo** | A picture to the left of the time. You pick the file: PNG, JPEG, SVG or PDF. None at first. |
| **Hot key** | A key that shows the screen from anywhere, and closes it. You pick it. None at first. |
| **Hot corner** | A corner of the display. Rest the pointer there and the screen shows. Off at first. |
| **Keep the Mac awake while agents work** | Holds off the Mac's idle sleep while at least one session works, and lets go when none does. A blocked or done session does not count. The display still sleeps, so it stays your lock. Only with Jig or Claude Code on this Mac as the source. Off at first. |
| **Launch at login** | Starts Jig Screen when you log in. Homebrew's service does that too, so you don't need both. |

The screen does not show by itself while a video, a call or a presentation keeps the display
awake. The hot key and the hot corner show it anyway. Nothing shows over the lock screen.

With **Hide names** on, the screen reads like this:

![The screen with Hide names on: each session is Session 1, Session 2, with its state and its time](docs/hide-names.jpg)

### The menu bar icon

The icon is a small agent's head. While agents work, three dots move inside it, and a number
beside it says how many. A stalled agent is not counted. Hover to read the counts, with what
waits on you. The hover text names no session, so **Hide names** has nothing to hide there.
With **Reduce motion** on in macOS, the dots stay still.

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
  it waits, and how long. With Jig, the question itself and the issue. With a photo background, the photos turn gray while a session waits on
  you, so the panel's colors stand out. A question in the inbox keeps the color: its count is amber.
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
  deploy), says "background work" and is never stalled. A worker with no issue has no row.
  Click a worker to see its log: the worker's own, then its Claude session's. The window reads
  them again every 5 seconds. With a status from another Mac, the log is not here: the window says
  what to run there.
- **Each fleet** has one line under the agents: its repo, the computer it runs on, how many of its workers
  are on an issue, and how many are **empty** (they have none). The empty ones turn amber when one had no issue for over
  2 minutes, unless the fleet is stopping. That is time lost: give it more issues, or stop it.
- **Done.** The two sessions that finished last, one line each.
- **Footer.** The age of the data. With Jig, also three counts of the issues outside the sessions: **Decisions** (the issues that wait
  on you, in amber), **To do** (the issues an agent can take) and **Shipped today**.
  A count of failed items shows when there is one.
- **Each project's issues** (with Jig), in one row under those counts: its alerts (⚠), its decisions and its to-dos.
  The numbers are those of `jig counts <owner/name>`. A project with none of the three has no row. With one
  project in all, the counts say the same, so a row shows only for an alert.
- **Room for it all.** The lists share the panel's height. The blocked list comes first:
  - An agent's row gets smaller as more agents work: two lines each (up to 5 agents), then one
    line each (up to 8). With more, a project with one agent becomes a cell in a grid of two
    columns, with no name above it. The panel shows 16 agents.
  - The done list gives way before the agents go to a grid. Its count stays on top. The projects'
    issues give way next.
- The blocked count breathes slowly while it is above zero. With **Reduce motion** on in macOS,
  nothing on the screen moves.
- The panel dims when the data is more than 2 minutes old.
- The clock and the panel move a few points every 3 minutes. That guards against burn-in.
- **Plan limits**, in the footer: how much of Claude's 5-hour limit and weekly limit you used, and
  when each resets. Amber from 80%, red from 95%. A reading over 30 minutes old is dim, and the footer
  says its age. With no reading, nothing shows. See [Plan limits](#plan-limits).
- **A processor line**, along the bottom edge. It shows how busy this Mac is: empty is idle, the
  full width is every core full. Its color is the load too: green up to 30%, yellow at 60%, red from
  85%, with a soft glow. It reads this Mac's own processors every 2 seconds, with any data source.

## Plan limits

Claude Code tells its status line, and nothing else, how much of your plan's limits you used. So the
numbers come from the status line. They need a Pro or Max plan, and show after a session's first reply.

- **With Jig:** Jig's status line keeps them, and `jig status --json` passes them on as `limits`.
  Nothing to turn on.
- **With no Jig:** turn on **Plan limits** in the menu. It adds a step to the `statusLine` in
  `~/.claude/settings.json`. The step saves each session's last reading in
  `~/Library/Application Support/Jig Screen/limits`, then runs your own status line, so it still shows.
  A copy of your settings as they were stays beside them, as `settings.json.jig-screen`. Turn it off,
  and your old status line is back. Nothing else changed in the file since? Then the whole file is back
  as it was.

The newest reply on this Mac wins. Use on another device or on claude.ai shows at the next reply here.

## What waits on you

![The inbox, from the sample data](docs/inbox.png)

The inbox comes with [Jig](#with-jig). It is a small window with one card for each thing that waits on you.
It has the panel's look: three counts on top, then a list under each colored heading. A card says how
long it has waited.

- **A question** has its answers as buttons. The first one is Jig's pick. A press writes your answer
  on the GitHub issue at once, and an agent takes it from there.
- **Later** puts it off. **More** shows what each answer does, and takes your own words.
- **Blocked on you** lists each session that stopped for you. Its button opens the session in the Claude app.
- **Decided for you** lists the picks Jig made without asking in the last 7 days, newest first, with
  how long ago each was made. **Change** hands one back to an agent, with your words. The list shows 8;
  **Show all** shows the rest.
- With nothing waiting, one green line says so.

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

[Jig](https://hammaridgeventures.com/jig?utm_source=github&utm_medium=readme&utm_campaign=free-screen) is a paid Claude Code plugin that runs your GitHub issues as
a work queue for agents. Jig Screen is free and works without it. To try Jig first, install
[Jig Core](https://github.com/HammaRidgeVentures/jig-core), its free edition: one issue at a time.
With the full Jig, the screen has more:

- each question that waits on you, in full, with its answers as buttons
- the counts of issues: decisions, to do, and shipped today, and which project they are in
- the issue each agent works on
- fleet workers and their logs, and the fleet slots that sit empty

![The screen with Jig, from sample data](docs/screen-jig.png)

The links to Jig's page, here and in the app, say which link you clicked, so we can count them. The app itself
sends nothing: your browser opens the page.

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

Anything can write this file, so the screen can show agents that are not Claude Code. Its shape is in
[docs/status-file.md](docs/status-file.md), and a sample is [`mock/status.json`](mock/status.json).

## Screensavers

Pick one in the menu, under **Screensaver**. Each one shows behind the clock and the panel.

- **Flying workbenches.** A flock of woodworking benches flies across a night sky, each on two small
  jets. A robot works at a bench for each session:
  - It planes, saws or swings a mallet while the session works. It is faster when the session calls tools.
  - A birdhouse grows at the right end of its bench as the session works: a floor, then walls, then the hole.
    It gets no roof before the session is done.
  - It sleeps when the session stalls, and its bench hangs to one side.
  - When the session waits on you, its bench brakes and flies to the middle of the screen, and the sky turns gray.
    Then the robot waves, under a red question mark. You answer, the color comes back, and the bench flies on.
  - When the session finishes, the roof drops on the birdhouse. The robot lifts it over its head, sets it down
    on the bench, and jets away. From then on, the bench carries the finished birdhouse, with a green mark.
    If the bench is off the screen or behind the panel then, the robot works on until it is in clear view.

  So you can tell what happened to a session from across the room, without reading a word:

  ![A robot's session needs you: its bench flies to the middle and the sky turns gray. You answer, and it flies on. Another robot finishes, and lifts its birdhouse over its head](docs/flying-workbenches.webp)

  A bench moves only for a change that happens while the screen is up. A session that was done before the
  screen came up shows as done at once.

  The sky always has at least 10 benches in it: the ones with nobody at them fill it up. The benches
  pass behind the clock and the panel. Up to 12 sessions get a robot.

  ![The flying workbenches at work, and the same sky in gray while two sessions wait on you](docs/flying.jpg)
- **Built-in pictures.** Four abstract ones, one after another. A new install starts with them.
- **Your photos.** Choose a folder. The app shows its photos in a random order, each with a
  slow pan and zoom (the Ken Burns effect) and a cross-fade. It reads the folders inside it too.
- **Plain color.** Four dark colors.

When a session needs you, every screensaver turns gray, so the red stands out.
With **Reduce motion** on in macOS, the benches stand still, and each state shows at once.

The built-in pictures are in [`mock/photos`](mock/photos). You can use them.

Over a photo, the clock and the panel sit on a dark, see-through card. White
text on it passes WCAG AA contrast (4.5 to 1) on a pure white photo.

To add a screensaver, add a case to `BackgroundKind`, write a type that conforms to `SaverBackground` in
`Sources/JigScreen/Backgrounds/`, and list it in `Backgrounds.all`.

## Work on it

| Command | What it does |
| --- | --- |
| `make check` | Runs the checks for the status file, the panel's numbers and the benches' moves. |
| `make snapshot` | Draws the pictures in `docs/` from the sample data, with no display needed. It needs Python's Pillow. |
| `make film` | Makes the video in `docs/` from made-up sessions. It needs `ffmpeg`, `img2webp` and Python's Pillow. |
| `make flying-film` | Makes the video of the flying workbenches in `docs/`, the same way. |
| `make app` | Builds `build/Jig Screen.app`. |

The code is SwiftUI in an `NSHostingView`. It has no web view and no outside packages.

Found a bug, or want something? [Open an issue](https://github.com/HammaRidgeVentures/jig-ui-macos/issues).
For a bug, add what `jig-screen --version` and `jig-screen --status` print, and your macOS version.

- `Sources/JigScreenCore` — the status file's shape, the reader for Claude Code's sessions, and what the
  panel shows from them. No UI.
- `Sources/JigScreen` — the app: the idle watch, the windows, the views, the menu.
- `Sources/jig-screen-check` — the checks, as a plain program.

A snapshot takes more options:

```bash
"$(swift build --show-bin-path)/JigScreen" --snapshot out.png --size 1440x900 --source status.json --photos ~/Pictures --clear --agents 12 --logo logo.png
```

`--flying` draws the flying workbenches, and `--at 12.5` picks the moment in their moves.
`--source claude` draws your own sessions. `--no-queue` draws the sample as a Mac with no Jig shows it.

## Limits

- A permission prompt stays under **Blocked on you** until that session's next tool call.
- A session whose turn ended (🔴, 🔵, 🟢) needs Jig 0.15.0 or newer. With an older Jig, it is not on the panel.
- **Shipped today** counts by this Mac's day. The status file holds the last 24 hours.
- With Jig, a file or a web address, the strip starts empty when the app starts. It fills as the app
  watches. With Claude Code as the source, it is full at once.
- A session that runs one command for more than 10 minutes shows as stalled.
- With Claude Code as the source, a session whose turn ended shows as done, also when it left work running.
- The amber on an empty fleet slot needs a Jig newer than 0.48.2. An older one starts a slot's time over at each look for an issue.
- Jig has no failed state yet, so **failed** is 0 with Jig's own data.
- **Keep the Mac awake** does not work with the lid closed: that needs an administrator's helper. With a file or a web address as the source, it holds nothing, because those agents run on another computer.
- The battery line shows on a Mac on its battery at 20% or less, while a session works. A Mac with no battery never shows it. With a file or a web address as the source, it does not show.
- The app is not notarized. A Mac that did not build it will refuse to open it. Homebrew and
  `make install` both build it on your Mac.

## License

MIT. See [LICENSE](LICENSE).
