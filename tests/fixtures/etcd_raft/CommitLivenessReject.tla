---- MODULE CommitLivenessReject ----
\* Server 1 leads term 1 with two entries; server 2 has an empty log. Each loop
\* iteration sends the request SendThrough(1, 2, 2) sends, plus a request that
\* starts past server 2's log. Server 2 only receives and rejects the second one,
\* so the first one accumulates and entry 2 is never committed.
EXTENDS etcd_raftDefs

VARIABLES pc, k, snap

Lead == 1
Peer == 2
Grp == {1, 2}
Idx == 2
Loops == 3
LoopStart == 15
LoopEnd == 21

FullVars == <<pc, k, snap, vars>>
Rest == <<pendingMessages, serverVars, candidateVars, leaderVars, logVars,
          configVars, durableState, historyVars>>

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
      [] pc = 11 -> ClientRequest(1, 0)
      [] pc = 12 -> AppendEntriesToSelf(1)
      [] pc = 13 -> Ready(1)
      [] pc = 14 -> Recv(AppendEntriesResponse, 1, 1, HandleAppendEntriesResponse)
      [] pc = 15 -> AppendEntries(1, 2, <<1, 3>>)
      [] pc = 16 -> AppendEntries(1, 2, <<2, 3>>)
      [] pc = 17 -> Ready(1)
      [] pc = 18 -> \E m \in DOMAIN messages :
                        /\ m.mtype = AppendEntriesRequest /\ m.mprevLogIndex = 1
                        /\ HandleAppendEntriesRequest(2, 1, m)
      [] pc = 19 -> Ready(2)
      [] pc = 20 -> Recv(AppendEntriesResponse, 1, 2, HandleAppendEntriesResponse)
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
SendTaken == [][pc = 15 => SendThrough(Lead, Peer, Idx)]_FullVars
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

Accepted == [mtype |-> AppendEntriesRequest, msubtype |-> "app", mterm |-> 1,
             mprevLogIndex |-> 0, mprevLogTerm |-> 0, mentries |-> log[1],
             mcommitIndex |-> 0, msource |-> 1, mdest |-> 2]
LoopEntry ==
    (pc = LoopStart /\ k > 0) =>
        /\ Rest = snap
        /\ messages = [m \in {Accepted} |-> k]

\* Under the current definitions, the delivery stays enabled but is never taken.
Delivery == ReceiveThrough(Lead, Peer, Idx)
Starved == (pc = LoopStart /\ k > 0) => ENABLED <<Delivery>>_vars
NeverTaken == [][pc >= LoopStart => ~<<Delivery>>_vars]_FullVars
====
