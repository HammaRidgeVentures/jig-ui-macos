# The status file

Jig Screen can read what your agents do from a file: pick **Data source**, then **A file…** or
**A web address…**. Anything can write this file. Jig writes it with `jig status --json`. The sample is
[`mock/status.json`](../mock/status.json).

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
- `counts` is optional: the issues of each repo, as `jig counts` has them. Its keys are `owner/name`, or
  `owner/name#label`. Each value has `ready` (to do), `you` (it waits on the owner) and `alerts`.
- `startable` is optional: the repos Jig can open a new session in, each as `owner/name`. A click on a
  to-do count of one runs `jig start <owner/name> --next <count>`: a new session opens there with
  `/jig:next` typed in. Without it, a to-do count is no link.
- `limits` is optional: Claude's plan limits, the newest reading on the Mac that wrote the file:
  `{"at", "fiveHour": {"used", "resetsAt"}, "sevenDay": {"used", "resetsAt"}}`. `used` is the percent
  used, 0 to 100. `at` is the time of the reply the reading came with. Either limit may be null. Without
  it, no limits show, unless the app's own **Plan limits** step has a reading on this Mac.
- `fleets` is optional: Jig's fleet runs (`jig fleet json`). A run has `run`, `repo`, `host`, `width`,
  `working`, `emptySlots`, `stopping` and `workers`. Each worker has `slot`, `state`,
  `issue`, `since`, `lastMove`, `lastMoveAt`, `stuck`, `background`, `log` and `claudeLog`. An agent whose
  `fleet` is `{"run", "slot"}` is that worker's session: it shows once, as the worker.
  The app reads a log only inside `~/.claude/jig/fleet`, and only a `.log` file.
- `activity` and `toolCalls` are optional. `activity` is the name of the tool the agent called last
  (`""` while it thinks). `toolCalls` counts its tool calls so far: the app draws the strip from
  how much it grows. With neither, the pulse and the strip follow `lastHeartbeat` alone.
