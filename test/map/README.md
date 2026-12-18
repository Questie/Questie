# Testing map redraws

Run `bash cli/test-map.sh` from the Questie root for the current working files. Pass a revision, for example
`bash cli/test-map.sh origin/perf/party-icon-budget`, to run the same tests against a temporary export.
The runner uses the fixtures from your checkout and the addon from the selected revision. It leaves branches and the index alone.

The normal `busted -p ".test.lua" .` run includes the clock tests, the placement tests in HereBeDragons and
`Redraw.test.lua`. The explicit command also runs `Redraw.spec.lua`. Those two checks expose existing failures on
master at `2a6ad7a61`. They deliberately fail when a marker is lost or duplicated. Move them into the normal suite
with their fixes. Keep the tests independent of Git branch names.

| Workload | What the check protects |
| --- | --- |
| [First map open](https://github.com/Questie/Questie/pull/8779#discussion_r4977689644) | Register in between two refreshes of the same destination. A temporary zone or continent filter must not strand the new marker. |
| [Hide-only snapshot](https://github.com/Questie/Questie/pull/8780#discussion_r4977711747) | Eight slots remain occupied while a three-icon draw fails. Hiding the holder must wake that draw without another packet. |
| [Competing retries](https://github.com/Questie/Questie/pull/8781#discussion_r4977750238) | Five accepted markers must keep their identity when another quest takes the freed slots. Check registration calls as well as the final count. |
| [Objectives setting](https://github.com/Questie/Questie/pull/8781#discussion_r4977750262) | Disable objectives while the draw is pending. Re-enable before the debounced refresh and check again after a progress update. |
| [Reset failure](https://github.com/Questie/Questie/pull/8781#discussion_r4977750276) | Inject a synchronous text load failure into the first batch. The next update must drain the queue and draw the objective. |
| [Overlapping cleanup](https://github.com/Questie/Questie/pull/8782#discussion_r4977795480) | Redraw the same special objective between batches. Check for duplicates on refresh and survivors on completion in normal and Hardcore modes. |

## Writing a timing test

Start with `dofile("setupTests.lua")` and install `test/fixtures/AsyncClock.lua` before loading ThreadLib or
other modules that capture timers. Use a fresh loader for each case. Call `clock:Restore()` in `after_each`.
The map fixture does the installation for you and checks for unexpected errors in `fixture:Finish()`.

- `clock:Advance(1.5)` moves time forward by 1.5 seconds and runs one frame. It fires each eligible timer once,
  in deadline order with insertion order breaking ties. A callback queued during that frame runs no earlier than the next one.
- `clock:Advance()` advances a single 60 Hz frame. ThreadLib resumes a coroutine once per tick and runs its
  completion callback on a separate tick. Put the competing event between these calls.
- `clock:Drain(10)` advances to deadlines until no work remains. It fails after ten frames if the queue still has work.
  Use explicit frames for tests that intentionally keep a ticker running.
- `clock:FailNext(owner, "Load", "injected failure")` replaces a dependency for one call. The original is available
  immediately to recovery code. A timer exception escapes the frame unless the code under test handles it.

The fixture runs the real quest renderer, frame pool and party queue. It simulates native buttons, publication,
text delivery and one peer. HUD counts measure Questie's registration requests. Live rendering and multiplayer
transport require separate checks.
