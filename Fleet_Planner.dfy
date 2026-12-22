// Fleet_Planner.dfy
// Autonomous construction fleet planner, progress-tracking model.
//
// How it works: every task keeps a "done so far" count. Each simulated hour, every working
// vehicle adds its rate to the task it is on. Several vehicles may share a task (up to
// MaxWorkers), a task is finished when done == totalCapacity, and a task can only be worked
// once all of its predecessors are finished.
//
// Run it with:   dafny run .\Fleet_Planner.dfy        (verify alone: dafny verify .\Fleet_Planner.dfy)

/******************************************************************************************************/
// SECTION 1: SITE SETUP  (the parts you edit)

// Enter fleet vehicles here!!!
// Standard(type) is the stock machine. VehicleSpec(type, rate) makes a different size,
// e.g. SmallExcavator(). Rate = bucket size * cycles per hour * efficiency.
function Fleet(): seq<Vehicle> {
  BuildFleet([Standard(Excavator), Standard(Excavator), Standard(Dozer), Standard(WheelLoader),
              Standard(DumpTruck), Standard(DumpTruck), Standard(DumpTruck),
              Standard(SkidSteer), Standard(Compactor)])
}

// Every road is (parent, child), matching the tree in Parent() below
function SiteRoads() : seq<Road> {
  [Road(Gate, ZoneA), Road(ZoneA, ZoneB), Road(ZoneB, ZoneC),
   Road(ZoneA, StockpileA), Road(ZoneB, StockpileB), Road(ZoneC, StockpileC)]
}

// How many vehicles a road can carry at once (1 = one-lane bridge)
function RoadLimit(r: Road): nat { 3 }

// How far should the scheduler look ahead for compatible tasks for the vehicle?
const TasksConsidered := 5

// Enter site tasks here!!! (the number in each comment is the task's id) This is the task tree after preprocessing
function SiteTasks(): seq<Task> {
  BuildTaskList([ // Work(type, totalCapacity, predecessors, zone)   Haul(type, totalCapacity, predecessors, from, to)
    // Phase 1: clearing
    Work(Grubbing,             500,  [],               ZoneA),        // 0
    Work(Grubbing,             1500, [],               ZoneB),        // 1
    Work(Grubbing,             3000, [],               ZoneC),        // 2
    Work(DebrisRemoval,        100,  [0],              ZoneA),        // 3
    Work(DebrisRemoval,        100,  [1],              ZoneB),        // 4
    Work(DebrisRemoval,        100,  [2],              ZoneC),        // 5

    // Phase 2: excavation and trenching
    Work(FoundationExcavation, 1500, [3],              ZoneA),        // 6
    Work(FoundationExcavation, 3000, [4],              ZoneB),        // 7
    Work(FoundationExcavation, 6000, [5],              ZoneC),        // 8
    Work(UtilityTrenching,     225,  [3],              ZoneA),        // 9
    Work(UtilityTrenching,     450,  [4],              ZoneB),        // 10
    Work(UtilityTrenching,     900,  [5],              ZoneC),        // 11

    // Phase 3: bedding, backfill, trench compaction
    Haul(DeliverMaterials,     300,  [0],              Gate, ZoneA),  // 12 sand delivery
    Haul(DeliverMaterials,     300,  [1, 12],          ZoneA, ZoneB), // 13 sand delivery
    Haul(DeliverMaterials,     300,  [2, 12],          ZoneA, ZoneC), // 14 sand delivery
    Work(PlaceSand,            100,  [3, 12],          ZoneA),        // 15
    Work(PlaceSand,            250,  [4, 13],          ZoneB),        // 16
    Work(PlaceSand,            500,  [5, 14],          ZoneC),        // 17
    Work(TrenchBackfill,       200,  [9],              ZoneA),        // 18
    Work(TrenchBackfill,       400,  [10],             ZoneB),        // 19
    Work(TrenchBackfill,       800,  [11],             ZoneC),        // 20
    Work(DirtCompaction,       3000, [18, 19, 20],     SiteWide),     // 21 SY

    // Phase 4: spoil handling
    Work(PileDirt,             1500, [6],              StockpileA),   // 22
    Haul(HaulToPile,           300,  [22],             StockpileA, StockpileC), // 23
    Work(PileDirt,             3000, [7],              StockpileB),   // 24
    Haul(HaulToPile,           300,  [24],             StockpileB, StockpileC), // 25
    Work(PileDirt,             6000, [8],              StockpileC),   // 26
    Work(LoadTruck,            10500,[23, 25, 26],     ZoneC),        // 27
    Haul(HaulOffSite,          10500,[27],             ZoneC, Gate),  // 28

    // Phase 5: grading, subgrade compaction, rock
    Work(Grading,              500,  [6, 21],          ZoneA),        // 29
    Work(Grading,              1000, [7, 21],          ZoneB),        // 30
    Work(Grading,              2500, [8, 21],          ZoneC),        // 31
    Haul(DeliverMaterials,     300,  [15],             Gate, ZoneA),  // 32 rock delivery
    Haul(DeliverMaterials,     300,  [16, 32],         ZoneA, ZoneB), // 33 rock delivery
    Haul(DeliverMaterials,     300,  [17, 32],         ZoneA, ZoneC), // 34 rock delivery
    Work(DirtCompaction,       3000, [29, 30, 31],     SiteWide),     // 35 SY, subgrade
    Work(PlaceRock,            200,  [32, 35],         ZoneA),        // 36
    Work(PlaceRock,            500,  [33, 35],         ZoneB),        // 37
    Work(PlaceRock,            1000, [34, 35],         ZoneC),        // 38
    Work(PlaceRock,            500,  [38],             ZoneC),        // 39 second lift

    // Phase 6: finish
    Work(Grading,              500,  [36, 37, 39],     SiteWide),     // 40 final fine grade
    Work(AsphaltCompaction,    5000, [40],             SiteWide),     // 41 SY
    Work(DebrisRemoval,        100,  [41],             SiteWide)      // 42 final cleanup
  ])
}

/******************************************************************************************************/
// SECTION 2: VEHICLES

datatype VehicleType = Excavator | Dozer | WheelLoader | DumpTruck | SkidSteer | Compactor

datatype Vehicle = Vehicle(
  id: nat,
  vehicleType: VehicleType,
  rate: nat   // units of work per hour (cubic yards, or square yards for the compactor)
)

datatype VehicleSpec = VehicleSpec(vehicleType: VehicleType, rate: nat)

// Vehicle constants
const DumpTruckCapacity: nat := 30  // cubic yards per trip (already inside DumpTruckRate)

// Capacity * CyclesPerHour * Efficiency (80 / 100)
const ExcavatorRate: nat := 4 * 150 * 80 / 100
const WheelLoaderRate: nat := 10 * 90 * 80 / 100
const DozerRate: nat := 14 * 60 * 80 / 100
const DumpTruckRate: nat := DumpTruckCapacity * 2 * 80 / 100
const SkidSteerRate: nat := 1 * 50 * 80 / 100
const CompactorRate: nat := 2000

// The stock rate for each machine type
function Rateof(v: VehicleType): nat {
  match v
    case Excavator => ExcavatorRate
    case WheelLoader => WheelLoaderRate
    case Dozer => DozerRate
    case DumpTruck => DumpTruckRate
    case SkidSteer => SkidSteerRate
    case Compactor => CompactorRate
}

function Standard(vt: VehicleType): VehicleSpec { VehicleSpec(vt, Rateof(vt)) }

// Example of a different-sized machine: a 2 CY bucket instead of 4 CY
function SmallExcavator(): VehicleSpec { VehicleSpec(Excavator, 2 * 150 * 80 / 100) }

function InsertByRate(x: VehicleSpec, sorted: seq<VehicleSpec>): seq<VehicleSpec>
  decreases |sorted|
{
  if |sorted| == 0 then [x]
  else if x.rate >= sorted[0].rate then [x] + sorted
  else [sorted[0]] + InsertByRate(x, sorted[1..])
}

function SortByRate(specs: seq<VehicleSpec>): seq<VehicleSpec>
  decreases |specs|
{
  if |specs| == 0 then []
  else InsertByRate(specs[0], SortByRate(specs[1..]))
}

function BuildFleet(specs: seq<VehicleSpec>): seq<Vehicle> {
  var sorted := SortByRate(specs);
  seq(|sorted|, i requires 0 <= i < |sorted| =>
        Vehicle(i, sorted[i].vehicleType, sorted[i].rate))
}

/******************************************************************************************************/
// SECTION 3: SITE MAP AND ROAD RESTRICTIONS

datatype Zone = Gate | ZoneA | ZoneB | ZoneC | StockpileA | StockpileB | StockpileC | SiteWide
datatype Road = Road(a: Zone, b: Zone)

// At most maxVehicles vehicles may be working on these tasks at the same time
datatype Restriction = Limit(tasks: set<nat>, maxVehicles: nat)

// Each zone's parent is the next zone toward the Gate (the site is a tree rooted at Gate)
function Parent(z: Zone): Zone {
  match z
  case Gate       => Gate
  case SiteWide   => SiteWide
  case ZoneA      => Gate
  case ZoneB      => ZoneA
  case ZoneC      => ZoneB
  case StockpileA => ZoneA
  case StockpileB => ZoneB
  case StockpileC => ZoneC
}

// Only here so Dafny can see that PathToGate terminates
function Depth(z: Zone): nat {
  match z
  case Gate       => 0
  case SiteWide   => 0
  case ZoneA      => 1
  case ZoneB      => 2
  case StockpileA => 2
  case ZoneC      => 3
  case StockpileB => 3
  case StockpileC => 4
}

// The roads you cross to get from a zone back to the Gate
function PathToGate(z: Zone): seq<Road>
  decreases Depth(z)
{
  if z == Gate || z == SiteWide then []
  else PathToGate(Parent(z)) + [Road(Parent(z), z)]
}

// A task uses a road if exactly one of its two endpoints is beyond that road
predicate UsesRoad(t: Task, r: Road) {
  (r in PathToGate(t.zone)) != (r in PathToGate(t.dest))
}

// For one road: the ids of every task whose trip crosses it
function TasksUsingRoad(tasks: seq<Task>, r: Road): set<nat> {
  set i: nat | i < |tasks| && UsesRoad(tasks[i], r)
}

// One restriction per road
function SiteRestrictions(tasks: seq<Task>): seq<Restriction>
  ensures |SiteRestrictions(tasks)| == |SiteRoads()|
  ensures forall k, i :: 0 <= k < |SiteRoads()| && 0 <= i < |tasks| ==>
            (i in SiteRestrictions(tasks)[k].tasks <==> UsesRoad(tasks[i], SiteRoads()[k]))
{
  seq(|SiteRoads()|, k requires 0 <= k < |SiteRoads()| =>
        Limit(TasksUsingRoad(tasks, SiteRoads()[k]), RoadLimit(SiteRoads()[k])))
}

/******************************************************************************************************/
// SECTION 4: TASKS

datatype TaskType =
    FoundationExcavation | UtilityTrenching | TrenchBackfill |  // Excavation Tasks (+LoadTruck)
    Grubbing | Grading |                                        // Dozer Tasks
    PlaceRock | PlaceSand | PileDirt | LoadTruck |              // Wheel Loader Tasks
    HaulOffSite | HaulToPile | DeliverMaterials |               // Dump Truck Tasks
    DebrisRemoval |                                             // Skid Steer Tasks (+PileDirt | Grading | Grubbing)
    DirtCompaction | AsphaltCompaction                          // Compactor Tasks

datatype TaskSpec = TaskSpec(
    taskType: TaskType, totalCapacity: nat,
    predecessors: seq<nat>, zone: Zone, dest: Zone)

datatype Task = Task(
    id: nat,
    taskType: TaskType,
    totalCapacity: nat, // in cubic yards or square yards depending on task type
    predecessors: seq<nat>,
    zone: Zone,
    dest: Zone
)

function Work(t: TaskType, cap: nat, pre: seq<nat>, z: Zone): TaskSpec {
  TaskSpec(t, cap, pre, z, z)
}

function Haul(t: TaskType, cap: nat, pre: seq<nat>, z: Zone, d: Zone): TaskSpec {
  TaskSpec(t, cap, pre, z, d)
}

function MakeTask(id: nat, s: TaskSpec): Task {
  Task(id, s.taskType, s.totalCapacity, s.predecessors, s.zone, s.dest)
}

function BuildTaskList(specs: seq<TaskSpec>): seq<Task> {
  seq(|specs|, i requires 0 <= i < |specs| => MakeTask(i, specs[i]))
}

predicate IsHaul(t: TaskType) { t in {HaulOffSite, HaulToPile, DeliverMaterials} }

// How many vehicles may work on one task at the same time (tune these)
function MaxWorkers(t: TaskType): nat {
  if t == LoadTruck then 1                              // the loader fills one truck at a time
  else if IsHaul(t) then 3                              // several trucks can share a haul
  else if t in {FoundationExcavation, Grubbing} then 2
  else 1
}

predicate CanPerform(v: VehicleType, t: Task)
{
    match v
    case Excavator => t.taskType in {FoundationExcavation, UtilityTrenching, TrenchBackfill, LoadTruck}
    case Dozer => t.taskType in {Grubbing, Grading}
    case WheelLoader => t.taskType in {PlaceRock, PlaceSand, PileDirt, LoadTruck}
    case DumpTruck => t.taskType in {HaulOffSite, HaulToPile, DeliverMaterials}
    case SkidSteer => t.taskType in {DebrisRemoval, Grading, Grubbing, PlaceRock, PlaceSand, PileDirt}
    case Compactor => t.taskType in {DirtCompaction, AsphaltCompaction}
}

predicate Compatible(v: Vehicle, t: Task) { CanPerform(v.vehicleType, t) }

/******************************************************************************************************/
// SECTION 5: WELL-FORMEDNESS CHECKS

predicate ValidFleet(fleet: seq<Vehicle>) {
  forall i :: 0 <= i < |fleet| ==> fleet[i].id == i && fleet[i].rate > 0
}

// ids match positions, every task has work to do, predecessors have lower ids (so no cycles)
predicate ValidTasks(tasks: seq<Task>) {
  forall i :: 0 <= i < |tasks| ==>
    tasks[i].id == i &&
    tasks[i].totalCapacity > 0 &&
    forall j :: 0 <= j < |tasks[i].predecessors| ==> tasks[i].predecessors[j] < i
}

// Property 5 (first half): every task has at least one vehicle that can do it
predicate Covered(fleet: seq<Vehicle>, tasks: seq<Task>) {
  forall t :: 0 <= t < |tasks| ==>
    exists v :: 0 <= v < |fleet| && Compatible(fleet[v], tasks[t])
}

/******************************************************************************************************/
// SECTION 6: SIMULATION STATE

datatype Job = Idle | On(task: nat)       // what one vehicle is doing this hour

datatype State = State(
    time: nat,           // hours elapsed
    done: seq<nat>,      // done[t] = how much of task t is finished
    jobs: seq<Job>,      // jobs[v] = what vehicle v is doing (one value per vehicle: property 1)
    busy: seq<nat>)      // busy[v] = hours vehicle v has spent working

function Start(tasks: seq<Task>, fleet: seq<Vehicle>): State {
  State(0, seq(|tasks|, t => 0), seq(|fleet|, v => Idle), seq(|fleet|, v => 0))
}

const Lookahead: nat := TasksConsidered     // a free vehicle considers its next 5 unfinished compatible tasks

function MinNat(a: nat, b: nat): nat { if a < b then a else b }

predicate Complete(tasks: seq<Task>, done: seq<nat>, t: nat) {
  t < |tasks| && t < |done| && done[t] >= tasks[t].totalCapacity
}

predicate AllComplete(tasks: seq<Task>, done: seq<nat>) {
  forall t :: 0 <= t < |tasks| ==> Complete(tasks, done, t)
}

predicate PredsComplete(tasks: seq<Task>, done: seq<nat>, t: nat) {
  t < |tasks| &&
  forall j :: 0 <= j < |tasks[t].predecessors| ==> Complete(tasks, done, tasks[t].predecessors[j])
}

function WorkerSet(jobs: seq<Job>, t: nat): set<nat> {
  set v: nat | v < |jobs| && jobs[v] == On(t)
}

function WorkersOn(jobs: seq<Job>, t: nat): nat { |WorkerSet(jobs, t)| }

function GroupWorkerSet(jobs: seq<Job>, group: set<nat>): set<nat> {
  set v: nat | v < |jobs| && jobs[v].On? && jobs[v].task in group
}

function GroupLoad(jobs: seq<Job>, group: set<nat>): nat { |GroupWorkerSet(jobs, group)| }

predicate AnyWorking(jobs: seq<Job>) {
  exists v :: 0 <= v < |jobs| && jobs[v].On?
}

// Would one more vehicle on task t keep every road it uses within its limit?
predicate RoadsAllow(restr: seq<Restriction>, jobs: seq<Job>, t: nat) {
  forall k :: 0 <= k < |restr| && t in restr[k].tasks ==>
    GroupLoad(jobs, restr[k].tasks) < restr[k].maxVehicles
}

// Can idle vehicle v start (or join) task t right now?
predicate CanStart(tasks: seq<Task>, fleet: seq<Vehicle>, restr: seq<Restriction>,
                   s: State, v: nat, t: nat) {
  v < |fleet| && t < |tasks| &&
  Compatible(fleet[v], tasks[t]) &&
  !Complete(tasks, s.done, t) &&
  PredsComplete(tasks, s.done, t) &&
  WorkersOn(s.jobs, t) < MaxWorkers(tasks[t].taskType) &&
  RoadsAllow(restr, s.jobs, t)
}

/******************************************************************************************************/
// SECTION 7: THE SAFETY AND LIVENESS PROPERTIES
//
// PROPERTY 1  Vehicle availability: a vehicle is on at most one task at a time.
//             Holds by construction: jobs[v] is a single value for each vehicle.
// PROPERTY 2  Compatibility: a vehicle only works on tasks it can perform.            (InvJobs)
// PROPERTY 3  Capacity: a task's progress never exceeds its total, and each hour a vehicle
//             adds at most its own rate.                                               (InvProgress, AddProgress)
// PROPERTY 4  Fleet limits: one job per vehicle that exists, and no task has more
//             workers than allowed.                                                    (InvShape, InvWorkers)
// PROPERTY 5  Task coverage: Covered() checks every task has a capable vehicle; the run reports
//             Stuck if tasks remain but nothing can start.                             (Covered, Outcome)
// PROPERTY 6  Scheduling correctness: a vehicle is only put on a task whose predecessors are
//             finished, and nothing has progress before its predecessors finish.      (InvJobs, InvPrecedence)
// PROPERTY 7  Completion time: the run reports Finished only when every task is complete,
//             and the project time is the hour count at that moment.                   (Run postcondition)
// PROPERTY 8  Idle-time correctness: for every vehicle, active hours + idle hours = project time.
//                                                                                      (InvBusy, ActivePlusIdle)
// PROPERTY 9  Road limits: no road group carries more vehicles than its limit.         (InvRoads)

// Property 4: Fleet limits: one job per vehicle that exists, and no task has more workers than allowed
// State Size: one entry per task, one per vehicle
predicate StateSize(tasks: seq<Task>, fleet: seq<Vehicle>, s: State) {
//length of done == length of tasks, length of jobs == length of fleet, length of busy == length of fleet
  |s.done| == |tasks| && |s.jobs| == |fleet| && |s.busy| == |fleet|
}

// Property 3: progress never exceeds the task's total
// Task Progress: no task exceeds its total capacity
predicate TaskProgress(tasks: seq<Task>, s: State) {
//length of done == length of tasks
  |s.done| == |tasks| &&
//for all tasks t, done[t] <= totalCapacity of task t
  forall t :: 0 <= t < |tasks| ==> s.done[t] <= tasks[t].totalCapacity
}

// Properties 2 and 6: assigned vehicles are compatible, and their task's predecessors are finished
// Active Job: every vehicle on a task is compatible with that task, and the task's predecessors are complete
predicate ActiveJob(tasks: seq<Task>, fleet: seq<Vehicle>, s: State) {
//length of jobs == length of fleet, length of done == length of tasks
  |s.jobs| == |fleet| && |s.done| == |tasks| &&
//for all vehicles v, where v has an id between 0 and the length of jobs and v is on a task implies...
  forall v :: 0 <= v < |s.jobs| && s.jobs[v].On? ==>
  //the task id is less than the length of tasks and...
    s.jobs[v].task < |tasks| &&
  //the vehicle is compatible with the task and...
    Compatible(fleet[v], tasks[s.jobs[v].task]) &&
  //the task's predecessors are complete
    PredsComplete(tasks, s.done, s.jobs[v].task)
}

// Property 4: no task has more workers than allowed
// Assigned Workers: every task has at most its maximum number of workers
predicate AssignedWorkers(tasks: seq<Task>, s: State) {
//for all tasks t, where t is an id between 0 and the length of tasks implies...
//that the number of workers on task t is less than or equal to the maximum number of workers allowed for that task type
  forall t :: 0 <= t < |tasks| ==> WorkersOn(s.jobs, t) <= MaxWorkers(tasks[t].taskType)
}

// Property 6: nothing has been worked on before its predecessors finished
// Task Precedence: every task that has progress has its predecessors complete
predicate TaskPrecedence(tasks: seq<Task>, s: State) {
//length of done == length of tasks
  |s.done| == |tasks| &&
//for all tasks t, where t is an id between 0 and the length of tasks and done[t] > 0 implies...
//that the tasks predecessors are complete
  forall t :: 0 <= t < |tasks| && s.done[t] > 0 ==> PredsComplete(tasks, s.done, t)
}

// Property 9: no road group carries more vehicles than its limit
// Road Capacity: every road group has at most its maximum number of vehicles
predicate RoadCapacity(restr: seq<Restriction>, s: State) {
//for all road groups k, where k is an id between 0 and the length of restrictions implies...
//that the number of vehicles on the tasks in the road group is less than or equal to the maximum number of vehicles allowed for that road group
  forall k :: 0 <= k < |restr| ==> GroupLoad(s.jobs, restr[k].tasks) <= restr[k].maxVehicles
}

// Property 8 (bookkeeping): a vehicle cannot have worked more hours than have passed
// Busy Hours: every vehicle's busy hours is less than or equal to the total number of hours that have passed
predicate BusyHours(fleet: seq<Vehicle>, s: State) {
//length of busy == length of fleet and for all vehicles v, where v is an id between 0 and the length of busy implies...
//that the number of hours vehicle v has worked is less than or equal to the total number of hours that have passed
  |s.busy| == |fleet| && forall v :: 0 <= v < |s.busy| ==> s.busy[v] <= s.time
}

// Valid Site: every vehicle is assigned a compatible task, no task has more than its maximum number of workers,
// and no road group has more vehicles than its maximum
predicate ValidSite(tasks: seq<Task>, fleet: seq<Vehicle>, restr: seq<Restriction>, s: State) {
  ActiveJob(tasks, fleet, s) && AssignedWorkers(tasks, s) && RoadCapacity(restr, s)
}

// Valid State: all properties hold for the current state
predicate ValidState(tasks: seq<Task>, fleet: seq<Vehicle>, restr: seq<Restriction>, s: State) {
  StateSize(tasks, fleet, s) && TaskProgress(tasks, s) && ValidSite(tasks, fleet, restr, s) &&
  TaskPrecedence(tasks, s) && BusyHours(fleet, s)
}

/******************************************************************************************************/
// SECTION 8: ONE HOUR OF SIMULATION  (Release -> Dispatch -> Advance)

// Step 1: vehicles whose task is finished become idle
function Release(tasks: seq<Task>, s: State): State
  ensures var r := Release(tasks, s);
          r.done == s.done && r.busy == s.busy && r.time == s.time && |r.jobs| == |s.jobs|
  ensures forall w :: 0 <= w < |s.jobs| ==>
            (Release(tasks, s).jobs[w] == s.jobs[w] || Release(tasks, s).jobs[w] == Idle)
{
  s.(jobs := seq(|s.jobs|, v requires 0 <= v < |s.jobs| =>
        if s.jobs[v].On? && Complete(tasks, s.done, s.jobs[v].task) then Idle else s.jobs[v]))
}

datatype Choice = NoChoice | Choose(task: nat)

// The first task vehicle v can start, looking only at the first `Lookahead` unfinished
// tasks it is compatible with (scanning in id order from task t)
function PickTask(tasks: seq<Task>, fleet: seq<Vehicle>, restr: seq<Restriction>,
                  s: State, v: nat, t: nat, seen: nat): Choice
  ensures PickTask(tasks, fleet, restr, s, v, t, seen).Choose? ==>
            CanStart(tasks, fleet, restr, s, v, PickTask(tasks, fleet, restr, s, v, t, seen).task)
  decreases |tasks| - t
{
  if t >= |tasks| || seen >= Lookahead then NoChoice
  else if v >= |fleet| then NoChoice
  else if !Compatible(fleet[v], tasks[t]) || Complete(tasks, s.done, t) then
    PickTask(tasks, fleet, restr, s, v, t + 1, seen)          // not in this vehicle's window
  else if CanStart(tasks, fleet, restr, s, v, t) then Choose(t)
  else PickTask(tasks, fleet, restr, s, v, t + 1, seen + 1)   // in the window but blocked
}

// Step 2: idle vehicles, in id order, each take a task. The state is updated after every
// pick, so the next vehicle sees it (this is what keeps the worker and road limits honest).
function Dispatch(tasks: seq<Task>, fleet: seq<Vehicle>, restr: seq<Restriction>,
                  s: State, v: nat): State
  requires ValidSite(tasks, fleet, restr, s)
  ensures ValidSite(tasks, fleet, restr, Dispatch(tasks, fleet, restr, s, v))
  ensures var r := Dispatch(tasks, fleet, restr, s, v);
          r.done == s.done && r.busy == s.busy && r.time == s.time && |r.jobs| == |s.jobs|
  decreases |fleet| - v
{
  if v >= |fleet| || v >= |s.jobs| then s
  else if s.jobs[v] != Idle then Dispatch(tasks, fleet, restr, s, v + 1)
  else
    match PickTask(tasks, fleet, restr, s, v, 0, 0)
    case NoChoice => Dispatch(tasks, fleet, restr, s, v + 1)
    case Choose(t) =>
      AssignKeepsInv(tasks, fleet, restr, s, v, t);
      Dispatch(tasks, fleet, restr, s.(jobs := s.jobs[v := On(t)]), v + 1)
}

// Step 3: every working vehicle adds its rate to its task (capped at the task total)
function AddProgress(tasks: seq<Task>, fleet: seq<Vehicle>, s: State, v: nat): State
  requires TaskProgress(tasks, s)
  ensures var r := AddProgress(tasks, fleet, s, v);
          |r.done| == |s.done| && |r.busy| == |s.busy| && r.jobs == s.jobs && r.time == s.time
  ensures TaskProgress(tasks, AddProgress(tasks, fleet, s, v))
  ensures forall t :: 0 <= t < |s.done| ==> AddProgress(tasks, fleet, s, v).done[t] >= s.done[t]
  ensures forall t :: 0 <= t < |s.done| && AddProgress(tasks, fleet, s, v).done[t] != s.done[t] ==>
            exists w :: v <= w < |s.jobs| && s.jobs[w] == On(t)
  ensures forall w :: 0 <= w < |s.busy| ==>
            (w < v ==> AddProgress(tasks, fleet, s, v).busy[w] == s.busy[w]) &&
            (w >= v ==> s.busy[w] <= AddProgress(tasks, fleet, s, v).busy[w]
                          <= s.busy[w] + 1)
  decreases |fleet| - v
{
  if v >= |fleet| || v >= |s.jobs| || v >= |s.busy| then s
  else match s.jobs[v]
    case Idle => AddProgress(tasks, fleet, s, v + 1)
    case On(t) =>
      if t >= |tasks| || t >= |s.done| then AddProgress(tasks, fleet, s, v + 1)
      else
        var newDone := MinNat(tasks[t].totalCapacity, s.done[t] + fleet[v].rate);
        AddProgress(tasks, fleet,
          s.(done := s.done[t := newDone], busy := s.busy[v := s.busy[v] + 1]), v + 1)
}

function Advance(tasks: seq<Task>, fleet: seq<Vehicle>, s: State): State
  requires TaskProgress(tasks, s)
  ensures var r := Advance(tasks, fleet, s);
          r.jobs == s.jobs && r.time == s.time + 1 && |r.done| == |s.done| && |r.busy| == |s.busy|
  ensures TaskProgress(tasks, Advance(tasks, fleet, s))
  ensures forall t :: 0 <= t < |s.done| ==> Advance(tasks, fleet, s).done[t] >= s.done[t]
  ensures forall t :: 0 <= t < |s.done| && Advance(tasks, fleet, s).done[t] != s.done[t] ==>
            exists w :: 0 <= w < |s.jobs| && s.jobs[w] == On(t)
  ensures BusyHours(fleet, s) ==> BusyHours(fleet, Advance(tasks, fleet, s))
{
  var s2 := AddProgress(tasks, fleet, s, 0);
  s2.(time := s2.time + 1)
}

/******************************************************************************************************/
// SECTION 9: PROOFS THAT EACH STEP KEEPS THE INVARIANT

// Finite-set fact: a subset is no larger
lemma SubsetCard<T>(a: set<T>, b: set<T>)
  requires a <= b
  ensures |a| <= |b|
  decreases |b|
{
  if a != b {
    var e :| e in b && e !in a;
    assert |b - {e}| < |b|;
    SubsetCard(a, b - {e});
  }
}

// Giving idle vehicle v the task t changes the worker sets in a known way
lemma WorkerSetAssign(jobs: seq<Job>, v: nat, t: nat, u: nat)
  requires v < |jobs| && jobs[v] == Idle
  ensures WorkerSet(jobs[v := On(t)], u) ==
          (if u == t then WorkerSet(jobs, u) + {v} else WorkerSet(jobs, u))
{
  var jobs2 := jobs[v := On(t)];
  var rhs := if u == t then WorkerSet(jobs, u) + {v} else WorkerSet(jobs, u);
  /* forall x: nat
    ensures x in WorkerSet(jobs2, u) <==> x in rhs
  { } */
}

lemma GroupSetAssign(jobs: seq<Job>, v: nat, t: nat, group: set<nat>)
  requires v < |jobs| && jobs[v] == Idle
  ensures GroupWorkerSet(jobs[v := On(t)], group) ==
          (if t in group then GroupWorkerSet(jobs, group) + {v} else GroupWorkerSet(jobs, group))
{
  var jobs2 := jobs[v := On(t)];
  var rhs := if t in group then GroupWorkerSet(jobs, group) + {v} else GroupWorkerSet(jobs, group);
  /* forall x: nat
    ensures x in GroupWorkerSet(jobs2, group) <==> x in rhs
  { } */
}

// Turning some vehicles idle can only shrink the worker sets
lemma WorkerSetSubset(a: seq<Job>, b: seq<Job>, u: nat)
  requires |a| == |b|
  requires forall w :: 0 <= w < |a| ==> a[w] == b[w] || a[w] == Idle
  ensures WorkerSet(a, u) <= WorkerSet(b, u)
{
  forall x | x in WorkerSet(a, u)
    ensures x in WorkerSet(b, u)
  { }
}

lemma GroupSetSubset(a: seq<Job>, b: seq<Job>, group: set<nat>)
  requires |a| == |b|
  requires forall w :: 0 <= w < |a| ==> a[w] == b[w] || a[w] == Idle
  ensures GroupWorkerSet(a, group) <= GroupWorkerSet(b, group)
{
  forall x | x in GroupWorkerSet(a, group)
    ensures x in GroupWorkerSet(b, group)
  { }
}

// If a task's predecessors are finished, they stay finished as progress only grows
lemma PredsCompleteMonotone(tasks: seq<Task>, d1: seq<nat>, d2: seq<nat>, t: nat)
  requires |d1| == |d2|
  requires forall i :: 0 <= i < |d1| ==> d1[i] <= d2[i]
  requires PredsComplete(tasks, d1, t)
  ensures PredsComplete(tasks, d2, t)
{
  /* forall j | 0 <= j < |tasks[t].predecessors|
    ensures Complete(tasks, d2, tasks[t].predecessors[j])
  {
    assert Complete(tasks, d1, tasks[t].predecessors[j]);
  } */
}

// Dispatch step: handing an idle vehicle a startable task keeps the safe part of the invariant
lemma AssignKeepsInv(tasks: seq<Task>, fleet: seq<Vehicle>, restr: seq<Restriction>,
                     s: State, v: nat, t: nat)
  requires ValidSite(tasks, fleet, restr, s)
  requires v < |s.jobs| && s.jobs[v] == Idle
  requires CanStart(tasks, fleet, restr, s, v, t)
  ensures ValidSite(tasks, fleet, restr, s.(jobs := s.jobs[v := On(t)]))
{
  var jobs2 := s.jobs[v := On(t)];

  // Properties 2 and 6: the new assignment is compatible and ready; the others are unchanged
  /* forall w | 0 <= w < |jobs2| && jobs2[w].On?
    ensures jobs2[w].task < |tasks|
    ensures Compatible(fleet[w], tasks[jobs2[w].task])
    ensures PredsComplete(tasks, s.done, jobs2[w].task)
  {
    if w != v { assert jobs2[w] == s.jobs[w]; }
  } */

  // Property 4: the chosen task had room for one more worker
  forall u | 0 <= u < |tasks|
    ensures WorkersOn(jobs2, u) <= MaxWorkers(tasks[u].taskType)
  {
    WorkerSetAssign(s.jobs, v, t, u);
    if u == t {
      assert v !in WorkerSet(s.jobs, t);
      assert |WorkerSet(s.jobs, t) + {v}| == |WorkerSet(s.jobs, t)| + 1;
    }
  }

  // Property 9: every road group containing the task had room for one more vehicle
  forall k | 0 <= k < |restr|
    ensures GroupLoad(jobs2, restr[k].tasks) <= restr[k].maxVehicles
  {
    GroupSetAssign(s.jobs, v, t, restr[k].tasks);
    if t in restr[k].tasks {
      assert v !in GroupWorkerSet(s.jobs, restr[k].tasks);
      assert |GroupWorkerSet(s.jobs, restr[k].tasks) + {v}|
             == |GroupWorkerSet(s.jobs, restr[k].tasks)| + 1;
    }
  }
}

// Release step keeps the whole invariant (it only turns vehicles idle)
lemma ReleaseKeepsInv(tasks: seq<Task>, fleet: seq<Vehicle>, restr: seq<Restriction>, s: State)
  requires ValidState(tasks, fleet, restr, s)
  ensures ValidState(tasks, fleet, restr, Release(tasks, s))
{
  var r := Release(tasks, s);

  /* forall w | 0 <= w < |r.jobs| && r.jobs[w].On?
    ensures r.jobs[w].task < |tasks|
    ensures Compatible(fleet[w], tasks[r.jobs[w].task])
    ensures PredsComplete(tasks, r.done, r.jobs[w].task)
  {
    assert r.jobs[w] == s.jobs[w];
  } */

  forall u | 0 <= u < |tasks|
    ensures WorkersOn(r.jobs, u) <= MaxWorkers(tasks[u].taskType)
  {
    WorkerSetSubset(r.jobs, s.jobs, u);
    SubsetCard(WorkerSet(r.jobs, u), WorkerSet(s.jobs, u));
  }

  forall k | 0 <= k < |restr|
    ensures GroupLoad(r.jobs, restr[k].tasks) <= restr[k].maxVehicles
  {
    GroupSetSubset(r.jobs, s.jobs, restr[k].tasks);
    SubsetCard(GroupWorkerSet(r.jobs, restr[k].tasks), GroupWorkerSet(s.jobs, restr[k].tasks));
  }
}

// The whole Dispatch step keeps the whole invariant
lemma DispatchKeepsInv(tasks: seq<Task>, fleet: seq<Vehicle>, restr: seq<Restriction>, s0: State)
  requires ValidState(tasks, fleet, restr, s0)
  ensures ValidState(tasks, fleet, restr, Dispatch(tasks, fleet, restr, s0, 0))
{
  var s1 := Dispatch(tasks, fleet, restr, s0, 0);
  assert ValidSite(tasks, fleet, restr, s1);
  assert s1.done == s0.done && s1.busy == s0.busy && s1.time == s0.time;
  assert StateSize(tasks, fleet, s1);
  assert TaskProgress(tasks, s1);
  assert TaskPrecedence(tasks, s1);
  assert BusyHours(fleet, s1);
}

// The Advance step keeps the whole invariant
lemma AdvanceKeepsInv(tasks: seq<Task>, fleet: seq<Vehicle>, restr: seq<Restriction>, s: State)
  requires ValidState(tasks, fleet, restr, s)
  ensures ValidState(tasks, fleet, restr, Advance(tasks, fleet, s))
{
  var s2 := Advance(tasks, fleet, s);

  // Jobs are unchanged, and predecessors that were finished stay finished
  /* forall w | 0 <= w < |s2.jobs| && s2.jobs[w].On?
    ensures PredsComplete(tasks, s2.done, s2.jobs[w].task)
  {
    PredsCompleteMonotone(tasks, s.done, s2.done, s2.jobs[w].task);
  } */

  // Property 6: progress only appears on tasks whose predecessors were finished
  /* forall t | 0 <= t < |tasks| && s2.done[t] > 0
    ensures PredsComplete(tasks, s2.done, t)
  {
    if s.done[t] > 0 {
      PredsCompleteMonotone(tasks, s.done, s2.done, t);
    } else {
      assert s2.done[t] != s.done[t];
      var w :| 0 <= w < |s.jobs| && s.jobs[w] == On(t);
      PredsCompleteMonotone(tasks, s.done, s2.done, t);
    }
  } */
}

// The starting state satisfies the invariant
lemma StartInv(tasks: seq<Task>, fleet: seq<Vehicle>, restr: seq<Restriction>)
  ensures ValidState(tasks, fleet, restr, Start(tasks, fleet))
{
  var s := Start(tasks, fleet);
  /* forall u: nat
    ensures WorkerSet(s.jobs, u) == {}
  {
    assert forall x: nat :: x !in WorkerSet(s.jobs, u);
  } */
  /* forall group: set<nat>
    ensures GroupWorkerSet(s.jobs, group) == {}
  {
    assert forall x: nat :: x !in GroupWorkerSet(s.jobs, group);
  } */
}

/******************************************************************************************************/
// SECTION 10: RUNNING THE SIMULATION

datatype Outcome = Finished | Stuck | OutOfTime
datatype Result = Result(outcome: Outcome, state: State, invariantsHeld: bool)

// Repeats Release -> Dispatch -> Advance until every task is finished.
//   Finished  = every task complete (state.time is the project completion time)
//   Stuck     = tasks remain but nothing can start (e.g. no vehicle can do some task: property 5)
//   OutOfTime = ran out of fuel (safety net so the run always ends)
function Run(tasks: seq<Task>, fleet: seq<Vehicle>, restr: seq<Restriction>,
             s: State, fuel: nat, ok: bool): Result
  requires ValidState(tasks, fleet, restr, s)
  ensures ValidState(tasks, fleet, restr, Run(tasks, fleet, restr, s, fuel, ok).state)
  ensures Run(tasks, fleet, restr, s, fuel, ok).outcome == Finished ==>
            AllComplete(tasks, Run(tasks, fleet, restr, s, fuel, ok).state.done)
  decreases fuel
{
  if AllComplete(tasks, s.done) then Result(Finished, s, ok)
  else if fuel == 0 then Result(OutOfTime, s, ok)
  else
    ReleaseKeepsInv(tasks, fleet, restr, s);
    var released := Release(tasks, s);
    DispatchKeepsInv(tasks, fleet, restr, released);
    var s1 := Dispatch(tasks, fleet, restr, released, 0);
    var ok1 := ok && ValidState(tasks, fleet, restr, s1);
    if !AnyWorking(s1.jobs) then Result(Stuck, s1, ok1)
    else
      AdvanceKeepsInv(tasks, fleet, restr, s1);
      Run(tasks, fleet, restr, Advance(tasks, fleet, s1), fuel - 1, ok1)
}

// Property 8: hours the vehicle was working
function ActiveTime(s: State, v: nat): nat {
  if v < |s.busy| then s.busy[v] else 0
}

// Property 8: hours the vehicle was available but not working
function IdleTime(s: State, v: nat): nat {
  if v < |s.busy| && s.busy[v] <= s.time then s.time - s.busy[v] else 0
}

lemma ActivePlusIdle(fleet: seq<Vehicle>, s: State, v: nat)
  requires BusyHours(fleet, s) && v < |fleet|
  ensures ActiveTime(s, v) + IdleTime(s, v) == s.time
{ }

lemma RunCorrect(tasks: seq<Task>, fleet: seq<Vehicle>, restr: seq<Restriction>, fuel: nat)
  requires ValidState(tasks, fleet, restr, Start(tasks, fleet))
  ensures var r := Run(tasks, fleet, restr, Start(tasks, fleet), fuel, true);
          ValidState(tasks, fleet, restr, r.state) &&
          (r.outcome == Finished ==> AllComplete(tasks, r.state.done)) &&
          (forall v :: 0 <= v < |fleet| ==>
              ActiveTime(r.state, v) + IdleTime(r.state, v) == r.state.time)
{
  var r := Run(tasks, fleet, restr, Start(tasks, fleet), fuel, true);
  forall v | 0 <= v < |fleet|
    ensures ActiveTime(r.state, v) + IdleTime(r.state, v) == r.state.time
  {
    ActivePlusIdle(fleet, r.state, v);
  }
}

method Main() {
  var tasks := SiteTasks();
  var fleet := Fleet();
  var restr := SiteRestrictions(tasks);
  StartInv(tasks, fleet, restr);
  RunCorrect(tasks, fleet, restr, 5000);

  print "tasks:                  ", |tasks|, "\n";
  print "tasks valid:            ", ValidTasks(tasks), "\n";
  print "fleet valid:            ", ValidFleet(fleet), "\n";
  print "fleet covers all tasks: ", Covered(fleet, tasks), "\n";

  var r := Run(tasks, fleet, restr, Start(tasks, fleet), 5000, true);

  print "outcome:                ", r.outcome, "\n";
  print "project time (hours):   ", r.state.time, "\n";
  print "invariants held hourly: ", r.invariantsHeld, "\n";
  print "final state valid:      ", ValidState(tasks, fleet, restr, r.state), "\n";

  var v := 0;
  while v < |fleet|
  {
    print "vehicle ", v, " ", fleet[v].vehicleType,
          ": active ", ActiveTime(r.state, v), " h, idle ", IdleTime(r.state, v), " h\n";
    v := v + 1;
  }
}
