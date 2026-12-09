---- MODULE CommitLivenessGrow ----
\* Server 1 leads term 1 and has acknowledged its own entry 1; server 2 has
\* acknowledged nothing. Each loop iteration appends a client entry and sends a
\* request from index 1 to the end of the log, plus the request
\* SendThrough(1, 2, 1) sends. Server 2 only appends from the newest long request,
\* which neither consumes it nor replies, so entry 1 is never committed.
EXTENDS etcd_raftDefs

VARIABLES pc, k, snap

Lead == 1
Peer == 2
Grp == {1, 2}
Idx == 1
Loops == 3
LoopStart == 14
LoopEnd == 20

FullVars == <<pc, k, snap, vars>>
Rest == <<pendingMessages, serverVars, candidateVars, leaderVars, commitIndex,
          configVars, historyVars>>

Recv(t, i, j, H(_, _, _)) ==
    \E m \in DOMAIN messages :
        /\ m.mtype = t /\ m.mdest = i /\ m.msource = j
        /\ H(i, j, m)

Step ==
    CASE pc = 0  -> Timeout(1)
      [] pc = 1  -> RequestVote(1, 1)
      [] pc = 2  -> RequestVote(1, 2)
      [] pc = 3  -> Ready(1)
      [] pc = 4  -> \E m \in DOMAIN messages :
                        m.mtype = RequestVoteRequest /\ UpdateTerm(2, 1, m)
      [] pc = 5  -> Recv(RequestVoteRequest, 2, 1, HandleRequestVoteRequest)
      [] pc = 6  -> Ready(2)
      [] pc = 7  -> Recv(RequestVoteResponse, 1, 1, HandleRequestVoteResponse)
      [] pc = 8  -> Recv(RequestVoteResponse, 1, 2, HandleRequestVoteResponse)
      [] pc = 9  -> BecomeLeader(1)
      [] pc = 10 -> ClientRequest(1, 0)
      [] pc = 11 -> AppendEntriesToSelf(1)
      [] pc = 12 -> Ready(1)
      [] pc = 13 -> Recv(AppendEntriesResponse, 1, 1, HandleAppendEntriesResponse)
      [] pc = 14 -> ClientRequest(1, 0)
      [] pc = 15 -> AppendEntries(1, 2, <<1, Len(log[1]) + 1>>)
      [] pc = 16 -> AppendEntries(1, 2, <<1, 2>>)
      [] pc = 17 -> Ready(1)
      [] pc = 18 -> \E m \in DOMAIN messages :
                        /\ m.mtype = AppendEntriesRequest
                        /\ Len(m.mentries) = Len(log[1])
                        /\ NoConflictAppendEntriesRequest(2, 1, m)
                        /\ HandleAppendEntriesRequest(2, 1, m)
      [] pc = 19 -> Ready(2)
      [] OTHER   -> FALSE

ReplayInit == Init /\ pc = 0 /\ k = 0 /\ snap = <<>>
ReplayNext ==
    /\ pc >= LoopStart => k < Loops
    /\ Step
    /\ RecordEvents
    /\ IF pc + 1 = LoopEnd THEN pc' = LoopStart /\ k' = k + 1
                           ELSE pc' = pc + 1 /\ k' = k
    /\ snap' = IF pc + 1 = LoopStart THEN Rest' ELSE snap
ReplaySpec == ReplayInit /\ [][ReplayNext]_FullVars

StepsAreNext == [][Next]_vars
StableInLoop ==
    [][pc >= LoopStart => StableReplicationNext(Lead, Grp) /\ vars' /= vars]_FullVars
SendTaken == [][pc = 16 => SendThrough(Lead, Peer, Idx)]_FullVars
ReadyTaken ==
    [][ /\ pc = 17 => Ready(1) /\ RecordEvents
        /\ pc = 19 => Ready(2) /\ RecordEvents ]_FullVars
ReceiveTaken == [][pc = 18 => ReceiveThrough(Lead, Peer, Idx)]_FullVars

Pending ==
    pc >= LoopStart =>
        /\ CurrentTermEntry(Lead, Idx)
        /\ commitIndex[Lead] < Idx
        /\ \A j \in Grp : currentTerm[j] <= currentTerm[Lead]
FairIdle ==
    pc >= LoopStart =>
        /\ ~ENABLED <<matchIndex[Lead][Lead] < Idx /\ AppendEntriesToSelf(Lead) /\ RecordEvents>>_vars
        /\ ~ENABLED <<AdvanceCommitIndex(Lead) /\ RecordEvents>>_vars
AckIdle == pc >= LoopStart => \A j \in Grp : ~ENABLED <<ReceiveAckThrough(Lead, j, Idx)>>_vars

Entries(len) == [i \in 1..len |-> [term |-> 1, type |-> ValueEntry, value |-> [val |-> 0]]]
Request(len) == [mtype |-> AppendEntriesRequest, msubtype |-> "app", mterm |-> 1,
                 mprevLogIndex |-> 0, mprevLogTerm |-> 0, mentries |-> Entries(len),
                 mcommitIndex |-> 0, msource |-> 1, mdest |-> 2]
LoopEntry ==
    (pc = LoopStart /\ k > 0) =>
        /\ Rest = snap
        /\ log = [i \in Server |-> Entries(k + 1)]
        /\ \A i \in Server : durableState[i].logEntries = log[i]
        /\ messages = [m \in {Request(i) : i \in 1..k + 1} |-> IF m = Request(1) THEN k ELSE 1]

\* Under the current definitions, the delivery stays enabled but is never taken.
Delivery == ReceiveThrough(Lead, Peer, Idx)
Starved == (pc = LoopStart /\ k > 0) => ENABLED <<Delivery>>_vars
NeverTaken == [][pc >= LoopStart => ~<<Delivery>>_vars]_FullVars
====
