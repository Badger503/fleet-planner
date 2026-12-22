type Process(==)
const P: set<Process>
datatype CState = Thinking | Hungry | Eating

datatype TSState = TSState(ticket: int, serving: int, cs: map<Process, CState>, t: map<Process, int>)   // This datatype makes the variables in TicketSystem available without a class.

predicate Valid(s: TSState) // Predicate that must be valid before and after every process, if it is then the program will verify as it will always be in a valid state as mentioned in PT1.
{
    && s.cs.Keys == s.t.Keys == P
    && s.serving <= s.ticket
    && (forall p :: p in P && s.cs[p] != Thinking ==> s.serving <= s.t[p] < s.ticket)
    && (forall p,q :: p in P && q in P && p != q && s.cs[p] != Thinking && s.cs[q] != Thinking ==> s.t[p] != s.t[q])
    && (forall p :: p in P && s.cs[p] == Eating ==> s.t[p] == s.serving)
    && (forall i :: s.serving <= i < s.ticket ==> TicketIsInUse(s, i))

    //&& (forall p :: p in P && s.cs[p] == Thinking ==> s.t[p] <= s.serving)
}

lemma MutualExclusion(s: TSState, p: Process, q: Process)   // This lemma proves that two processes cannot be in the Eating state at the same time.
    requires Valid(s) && p in P && q in P
    requires s.cs[p] == Eating && s.cs[q] == Eating
    ensures p == q
{
}

predicate Init(s: TSState) // Predicate that defines the initial state of the system.
{
    && s.cs.Keys == s.t.Keys == P
    && s.ticket == s.serving
    && forall p :: p in P ==> s.cs[p] == Thinking
}

predicate Next(s: TSState, s': TSState) // Predicate that defines the next state of the system.
{
    Valid(s) && exists p :: p in P && NextP(s, p, s')
}

lemma Invariance(s: TSState, s': TSState)   // This lemma pro=ves that if the system is in a valid state initially it will be in a valid state after every process
ensures Init(s) ==> Valid(s)
ensures Valid(s) && Next(s, s') ==> Valid(s')
{
  if Valid(s) && Next(s, s') {
    forall i | s'.serving <= i < s'.ticket // for every ticket number that is currently inbetween serving and the next ticket
    ensures TicketIsInUse(s', i) // ensure that all tickets i are in use
    {
      if i < s.ticket { // s.ticket = s'.t -- if ticket i is less than the ticket that was just issued, then it must have been in use before the process p was selected to run
        assert TicketIsInUse(s,i); // prove that all tickets less than the ticket just issued or the ticket of the process in question are in use
      }
    }
    assert Valid(s'); // finally, prove that the state s' is valid because all conditions are valid
  }
}

  //if Init(s) {
  //  assert Valid(s); // because all of the conditions in Init create a valid state, so if Init(s) is true then Valid(s) is also true.
  //}
  //if Valid(s) && Next(s, s') {
  //  var p :| p in P && NextP(s, p, s'); // create the variable p such that it satisfies the condition...
  //  forall i | s'.serving <= i < s'.ticket // for every ticket number that is currently inbetween serving and the next ticket
  //  ensures TicketIsInUse(s', i) // ensure that all tickets i are in use
  //  {
  //    if i < s.ticket { // s.ticket = s'.t -- if ticket i is less than the ticket that was just issued, then it must have been in use before the process p was selected to run
  //      assert TicketIsInUse(s,i); // prove that all tickets less than the ticket just issued or the ticket of the process in question are in use
  //      if !Enter(s, p, s') { // if the process p did not enter the serving state, then the process q that was using ticket i must be different than p
  //        var q :| q in P && s.cs[q] != Thinking && s.t[q] == i; // create a variable q such that it satisfies the condition...
  //        assert q != p;
  //      }
  //    }
  //  }
  //  assert Valid(s'); // finally, prove that the state s' is valid because all conditions are valid
  //}

    //if Request(s, p, s') {
    //  //assert s'.cs[p] == Hungry ==> s'.t[p] >= s'.serving;
    //  //assert s'.serving <= s'.ticket;
    //  //assert s'.cs.Keys == s'.t.Keys == P;
    //  //assert s'.serving <= s'.t[p] < s'.ticket;
    //  //assert TicketIsInUse(s', s.ticket);
    //  forall i | s'.serving <= i < s'.ticket
    //  ensures TicketIsInUse(s', i)
    //  {
    //    if i < s.ticket {
    //      assert s.serving <= i < s.ticket; // Not needed
    //      assert TicketIsInUse(s,i);
    //      var q :| q in P && s.cs[q] != Thinking && s.t[q] == i;
    //      assert q != p;
    //    }
    //  }
    //  assert Valid(s');
    //} else if Enter(s, p, s') {
    //  forall i | s'.serving <= i < s'.ticket
    //  ensures TicketIsInUse(s', i)
    //  {
    //    if i < s.ticket {
    //      assert s.serving <= i < s.ticket; // Not needed
    //      assert TicketIsInUse(s,i);
    //    }
    //  }
    //  assert Valid(s');
    //} else if Leave(s, p, s') {
    //  forall i | s'.serving <= i < s'.ticket
    //  ensures TicketIsInUse(s', i)
    //  {
    //    if i < s.ticket {
    //      assert s.serving <= i < s.ticket; // Not needed
    //      assert TicketIsInUse(s,i);
    //      var q :| q in P && s.cs[q] != Thinking && s.t[q] == i;
    //      assert q != p;
    //    }
    //  }
    //  assert Valid(s');
    //}
//  }
//}

//     && s.cs.Keys == s.t.Keys == P
//     && s.serving <= s.ticket
//     && (forall p :: p in P && s.cs[p] != Thinking ==> s.serving <= s.t[p] < s.ticket)
//     && (forall p,q :: p in P && q in P && p != q && s.cs[p] != Thinking && s.cs[q] != Thinking ==> s.t[p] != s.t[q])
//     && (forall p :: p in P && s.cs[p] == Eating ==> s.t[p] == s.serving)
//     && (forall i :: s.serving <= i < s.ticket ==> TicketIsInUse(s, i))

predicate NextP(s: TSState, p: Process, s': TSState)   // Predicate that defines the next state of the system for a specific process.
requires Valid(s) && p in P
{
    Request(s, p, s') || Enter(s, p, s') || Leave(s, p, s')
}

predicate Request(s: TSState, p: Process, s': TSState)  // This predicate defines the next state of the system when a process requests a ticket
requires Valid(s) && p in P
{
    && s.cs[p] == Thinking
    && s'.ticket == s.ticket + 1
    && s'.serving == s.serving
    && s'.t == s.t[p := s.ticket]
    && s'.cs == s.cs[p := Hungry]
}

predicate Enter(s: TSState, p: Process, s': TSState)    // This predicate defines the next state of the system when a process enters the serving state or is refused from entering the serving state.
requires Valid(s) && p in P
{
    && s.cs[p] == Hungry
    && s'.ticket == s.ticket
    && s'.serving == s.serving
    && s'.t == s.t
    && ((s.t[p] == s.serving && s'.cs == s.cs[p := Eating]) || (s.t[p] != s.serving && s'.cs == s.cs))
}

predicate Leave(s: TSState, p: Process, s': TSState)    // This predicate defines the next state of the system when a process leaves the serving state.
requires Valid(s) && p in P
{
    && s.cs[p] == Eating
    && s'.ticket == s.ticket
    && s'.serving == s.serving + 1
    && s'.t == s.t
    && s'.cs == s.cs[p := Thinking]
}

predicate TicketIsInUse(s: TSState, i: int) // This predicate defines that a ticket number is in use by a process.
requires s.cs.Keys == s.t.Keys == P
{
    exists p :: p in P && s.cs[p] != Thinking && s.t[p] == i
}

type Schedule = nat -> Process  // This defines the schedule like the RunFromSchedule method in Midterm_Project_PT1.dfy.

ghost predicate IsSchedule(schedule: Schedule)  // This predicate defines that a schedule must contain only processes from P.
{
    forall i :: schedule(i) in P
}

type Trace = nat -> TSState

ghost predicate IsTrace(trace: Trace, schedule: Schedule)  // This predicate defines that at each step in the trace, the system is valid.
requires IsSchedule(schedule)
{
    && Init(trace(0))
    && forall i : nat :: Valid(trace(i)) && NextP(trace(i), schedule(i), trace(i + 1))
}

ghost predicate FairSchedule(schedule: Schedule)    // This predicate ensures that no process is ignored forever.
{
    && IsSchedule(schedule)
    && forall p, n :: p in P ==> HasNext(schedule, p, n)
}

ghost predicate HasNext(schedule: Schedule, p: Process, n: nat) // This predicate ensures that a process will be selected from the schedule at some point in the future.
{
    exists n' :: n <= n' && schedule(n') == p
}

function CurrentlyServedProcess(s: TSState): Process    // This function returns the process that is currently being served.
requires Valid(s) && exists p :: p in P && s.cs[p] == Hungry
{
    assert TicketIsInUse(s, s.serving);
    var q :| q in P && s.cs[q] != Thinking && s.t[q] == s.serving;
    q
}

lemma GetNextStep(trace: Trace, schedule: Schedule, p: Process, n: nat) returns (n': nat)   // This lemma finds the next step a process is going to take and proves that nothing of importance changed while waiting for it.
  requires FairSchedule(schedule) && IsTrace(trace, schedule) && p in P // Requires that the schedule is fair and that the trace follows the schedule.
  requires trace(n).cs[p] != Thinking && trace(n).t[p] == trace(n).serving  // Requires that the process is not thinking and that the process is being served at step n.
  ensures n <= n' && schedule(n') == p  // Ensures that the next step is greater than or equal to n and that the process is selected at step n'.
  ensures trace(n').serving == trace(n).serving // Ensures that the serving number did not change while waiting for the process to be selected.
  ensures trace(n').cs[p] == trace(n).cs[p] // Ensures that the control state of the process did not change while waiting for the process to be selected.
  ensures trace(n').t[p] == trace(n).t[p] // Ensures that the ticket number of the process did not change while waiting for the process to be selected.
  ensures forall q :: q in P && trace(n).cs[q] == Hungry ==> trace(n').cs[q] == Hungry && trace(n').t[q] == trace(n).t[q]   // Ensures that for all processes that are hungry at step n, their control state and ticket number did not change while waiting for the process to be selected.
{
  assert HasNext(schedule, p, n);
  var u :| n <= u && schedule(u) == p;
  n' := n;
  while schedule(n') != p
    invariant n' <= u
    invariant trace(n').serving == trace(n).serving
    invariant trace(n').cs[p] == trace(n).cs[p]
    invariant trace(n').t[p] == trace(n).t[p]
    invariant forall q :: q in P && trace(n).cs[q] == Hungry ==>
                trace(n').cs[q] == Hungry && trace(n').t[q] == trace(n).t[q]
    decreases u - n'
  {
    n' := n' + 1;
  }
}

lemma Liveness(trace: Trace, schedule: Schedule, p: Process, n: nat) returns (n': nat)  // This lemma proves that if the schedule is fair and p is hungry at time n, then p is eating at some time n' >= n.
  requires FairSchedule(schedule) && IsTrace(trace, schedule) && p in P
  requires trace(n).cs[p] == Hungry
  ensures n <= n' && trace(n').cs[p] == Eating
{
  n' := n;
  while true
    invariant n <= n' && trace(n').cs[p] == Hungry // The invariant says that the loop will run while the process is still hungry and that n' will always be greater than or equal to n.
    decreases trace(n').t[p] - trace(n').serving // This decreases ensures that the loop will eventually terminate as the difference between the ticket number and serving number get closer.
  {
    var q := CurrentlyServedProcess(trace(n')); // Finds the process that is currently being served.
    if trace(n').cs[q] == Hungry {
      n' := GetNextStep(trace, schedule, q, n');    // Finds the next step that the process that is currently being served will take.
      n' := n' + 1; // increments n' which is the next step index to see what the next step will be for the process
      if p == q {   // If the process being served is the same process we are proving will enter the serving state we return n'
        return;
      }
    }
    n' := GetNextStep(trace, schedule, q, n');  // Finds the next step that the process that is currently being served will take.
    n' := n' + 1;
  }
}