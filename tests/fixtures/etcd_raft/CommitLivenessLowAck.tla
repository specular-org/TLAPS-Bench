---- MODULE CommitLivenessLowAck ----
\* Server 2 commits index 1 as leader of term 1. Server 1 then leads term 2 and
\* appends entry 2. Server 2 answers each request SendThrough(1, 2, 2) sends
\* with its commit index 1, below entry 2. Server 1 never receives those
\* acknowledgments, so entry 2 is never committed.
EXTENDS etcd_raftDefs

VARIABLES pc, k, snap

Lead == 1
Peer == 2
Grp == {1, 2}
Idx == 2
Loops == 3
LoopStart == 34
LoopEnd == 38

FullVars == <<pc, k, snap, vars>>
Rest == <<pendingMessages, serverVars, candidateVars, leaderVars, logVars,
          configVars, durableState, historyVars>>

Recv(t, i, j, H(_, _, _)) ==
    \E m \in DOMAIN messages :
        /\ m.mtype = t /\ m.mdest = i /\ m.msource = j
        /\ H(i, j, m)

Step ==
    CASE pc = 0  -> Timeout(2)
      [] pc = 1  -> RequestVote(2, 2)
      [] pc = 2  -> RequestVote(2, 1)
      [] pc = 3  -> Ready(2)
      [] pc = 4  -> \E m \in DOMAIN messages :
                        m.mtype = RequestVoteRequest /\ UpdateTerm(1, 2, m)
      [] pc = 5  -> Recv(RequestVoteRequest, 1, 2, HandleRequestVoteRequest)
      [] pc = 6  -> Ready(1)
      [] pc = 7  -> Recv(RequestVoteResponse, 2, 2, HandleRequestVoteResponse)
      [] pc = 8  -> Recv(RequestVoteResponse, 2, 1, HandleRequestVoteResponse)
      [] pc = 9  -> BecomeLeader(2)
      [] pc = 10 -> ClientRequest(2, 0)
      [] pc = 11 -> AppendEntriesToSelf(2)
      [] pc = 12 -> AppendEntries(2, 1, <<1, 2>>)
      [] pc = 13 -> Ready(2)
      [] pc = 14 -> Recv(AppendEntriesResponse, 2, 2, HandleAppendEntriesResponse)
      [] pc = 15 -> Recv(AppendEntriesRequest, 1, 2, HandleAppendEntriesRequest)
                    /\ log'[1] /= log[1]
      [] pc = 16 -> Recv(AppendEntriesRequest, 1, 2, HandleAppendEntriesRequest)
                    /\ pendingMessages' /= pendingMessages
      [] pc = 17 -> Ready(1)
      [] pc = 18 -> Recv(AppendEntriesResponse, 2, 1, HandleAppendEntriesResponse)
      [] pc = 19 -> AdvanceCommitIndex(2)
      [] pc = 20 -> Timeout(1)
      [] pc = 21 -> RequestVote(1, 1)
      [] pc = 22 -> RequestVote(1, 2)
      [] pc = 23 -> Ready(1)
      [] pc = 24 -> \E m \in DOMAIN messages :
                        m.mtype = RequestVoteRequest /\ UpdateTerm(2, 1, m)
      [] pc = 25 -> Recv(RequestVoteRequest, 2, 1, HandleRequestVoteRequest)
      [] pc = 26 -> Ready(2)
      [] pc = 27 -> Recv(RequestVoteResponse, 1, 1, HandleRequestVoteResponse)
      [] pc = 28 -> Recv(RequestVoteResponse, 1, 2, HandleRequestVoteResponse)
      [] pc = 29 -> BecomeLeader(1)
      [] pc = 30 -> ClientRequest(1, 0)
      [] pc = 31 -> AppendEntriesToSelf(1)
      [] pc = 32 -> Ready(1)
      [] pc = 33 -> Recv(AppendEntriesResponse, 1, 1, HandleAppendEntriesResponse)
      [] pc = 34 -> AppendEntries(1, 2, <<1, 3>>)
      [] pc = 35 -> Ready(1)
      [] pc = 36 -> Recv(AppendEntriesRequest, 2, 1, HandleAppendEntriesRequest)
      [] pc = 37 -> Ready(2)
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
SendTaken == [][pc = 34 => SendThrough(Lead, Peer, Idx)]_FullVars
ReadyTaken ==
    [][ /\ pc = 35 => Ready(1) /\ RecordEvents
        /\ pc = 37 => Ready(2) /\ RecordEvents ]_FullVars
ReceiveTaken == [][pc = 36 => ReceiveThrough(Lead, Peer, Idx)]_FullVars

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

LowAck == [mtype |-> AppendEntriesResponse, msubtype |-> "app", mterm |-> 2,
           msuccess |-> TRUE, mmatchIndex |-> 1, msource |-> 2, mdest |-> 1]
LoopEntry ==
    (pc = LoopStart /\ k > 0) =>
        /\ Rest = snap
        /\ messages = [m \in {LowAck} |-> k]

\* Under the current definitions, the delivery stays enabled but is never taken.
Delivery == ReceiveAckThrough(Lead, Peer, Idx)
Starved == (pc = LoopStart /\ k > 0) => ENABLED <<Delivery>>_vars
NeverTaken == [][pc >= LoopStart => ~<<Delivery>>_vars]_FullVars
====
