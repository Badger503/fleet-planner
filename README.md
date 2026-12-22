# Autonomous Construction Fleet Planner

This Dafny model simulates a fixed construction project. It assigns compatible vehicles to tasks whose predecessors are complete, advances task progress one hour at a time, and reports project duration and vehicle active/idle time.

## Run and verify

Install Dafny 4.11. This model was verified with 4.11; Dafny 3.10 reports executable-code errors. From this folder, run:

```powershell
dafny verify .\Fleet_Planner.dfy
dafny run .\Fleet_Planner.dfy
```

Verification should complete with no errors. For the configured fleet and task list, execution reports **Finished** after 123 simulated hours, with 43 tasks and the invariants holding throughout.

## Test Cases
In section 1 you can adjust the fleet, road limits, the number of tasks the schedule look ahead when assigning vehicles, and tasks. For this initial protoype of the program I suggest adding or removing vehicles from the fleet and/or changing the road limits to see the different results included in the report.

## Model and properties

The model checks vehicle/task compatibility, task progress limits, predecessor ordering, per-task worker limits, road concurrency limits, state validity, and active/idle hour accounting. The task list, fleet, work rates, site map, and limits are predefined in the Dafny file.

The site is represented as a road tree. Work progresses in whole-hour steps at fixed rates; travel time, vehicle failures, and real-world site dynamics are not modeled. A 5,000-hour fuel bound guarantees termination. The scheduler considers up to five compatible unfinished tasks per vehicle, so `Stuck` means this scheduling policy found no task to start, not necessarily that no possible schedule exists. The reported duration is for this configured simulation, not an optimized schedule.

## AI
Copilot was used to assist in the writing, debugging, and reviewing the code and this readme for the Autonomous Fleet Planner. The final report was written solely by myself.