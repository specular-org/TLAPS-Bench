---- MODULE CommitLivenessDuplicate ----
\* Same start as CommitLivenessLowAck, but server 1 receives the acknowledgment
\* of index 1, and a duplicate of the first request stays in flight. Each loop
\* iteration sends the request SendThrough(1, 2, 2) sends, from match index 1.
\* The network duplicates the stale request from index 0, and server 2 only
\* receives that copy and answers it. The new request accumulates and entry 2 is
\* never committed.
EXTENDS etcd_raftDefs

VARIABLES pc, k, snap

Lead == 1
Peer == 2
Grp == {1, 2}
Idx == 2
Loops == 3
LoopStart == 40
LoopEnd == 46

FullVars == <<pc, k, snap, vars>>
Rest == <<pendingMessages, serverVars, candidateVars, leaderVars, logVars,
          configVars, durableState, historyVars>>

Recv(t, i, j, H(_, _, _)) ==
    \E m \in DOMAIN messages :
        /\ m.mtype = t /\ m.mdest = i /\ m.msource = j
        /\ H(i, j, m)

Stale(m) == m.mtype = AppendEntriesRequest /\ m.mterm = 2 /\ m.mprevLogIndex = 0
DuplicateStale == \E m \in DOMAIN messages : Stale(m) /\ messages[m] = 1 /\ DuplicateMessage(m)
ReceiveStale == \E m \in DOMAIN messages : Stale(m) /\ HandleAppendEntriesRequest(2, 1, m)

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
      [] pc = 36 -> DuplicateStale
      [] pc = 37 -> ReceiveStale
      [] pc = 38 -> Ready(2)
      [] pc = 39 -> Recv(AppendEntriesResponse, 1, 2, HandleAppendEntriesResponse)
      [] pc = 40 -> AppendEntries(1, 2, <<2, 3>>)
      [] pc = 41 -> Ready(1)
      [] pc = 42 -> DuplicateStale
      [] pc = 43 -> ReceiveStale
      [] pc = 44 -> Ready(2)
      [] pc = 45 -> Recv(AppendEntriesResponse, 1, 2, HandleAppendEntriesResponse)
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
SendTaken == [][pc = 40 => SendThrough(Lead, Peer, Idx)]_FullVars
ReadyTaken ==
    [][ /\ pc = 41 => Ready(1) /\ RecordEvents
        /\ pc = 44 => Ready(2) /\ RecordEvents ]_FullVars
ReceiveTaken == [][pc = 43 => ReceiveThrough(Lead, Peer, Idx)]_FullVars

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

Request(prev) == [mtype |-> AppendEntriesRequest, msubtype |-> "app", mterm |-> 2,
                  mprevLogIndex |-> prev, mprevLogTerm |-> IF prev = 0 THEN 0 ELSE 1,
                  mentries |-> SubSeq(log[1], prev + 1, 2), mcommitIndex |-> 0,
                  msource |-> 1, mdest |-> 2]
LoopEntry ==
    (pc = LoopStart /\ k > 0) =>
        /\ Rest = snap
        /\ messages = [m \in {Request(0), Request(1)} |-> IF m = Request(0) THEN 1 ELSE k]

\* Under the current definitions, the delivery stays enabled but is never taken.
Delivery == ReceiveThrough(Lead, Peer, Idx)
Starved == (pc = LoopStart /\ k > 0) => ENABLED <<Delivery>>_vars
NeverTaken == [][pc >= LoopStart => ~<<Delivery>>_vars]_FullVars
====
