---- MODULE ResyncAcks ----
EXTENDS ConfirmedHistoryReplay

\* B leads C, D and T in epoch 1. T joins before B proposes (1,1).
\* Only C logs and ACKs the proposal, then restarts.
Proposed(k) ==
    CASE k < 35 -> FirstEpoch(k)
      [] k \in 35..45 -> JoinActive(k + 1)
      [] k = 46 -> FollowerProcessNEWLEADER(T, B)
      [] k = 47 -> LeaderProcessACKLD(B, T)
      [] k = 48 -> FollowerProcessUPTODATE(T, B)
      [] k = 49 -> LeaderProcessRequest(B)
      [] k = 50 -> FollowerProcessPROPOSAL(C, B)
      [] k = 51 -> LeaderProcessACK(B, C)
      [] k = 52 -> NodeCrash(C)
      [] k = 53 -> NodeStart(C)
      [] OTHER -> FALSE

\* C rejoins B, reporting (1,1) as its last logged transaction.
Rejoin(k) ==
    CASE k = 54 -> FLEReceiveNotmsg(B, C)
      [] k = 55 -> FLEReceiveNotmsg(D, C)
      [] k = 56 -> FLEReceiveNotmsg(T, C)
      [] k = 57 -> FLEReceiveNotmsg(C, B)
      [] k = 58 -> FLEReceiveNotmsg(C, D)
      [] k \in {59, 60} -> FLEReceiveNotmsg(C, T)
      [] k \in 61..64 -> FLEHandleNotmsg(C)
      [] k = 65 -> ConnectAndFollowerSendFOLLOWERINFO(B, C)
      [] k = 66 -> LeaderProcessFOLLOWERINFO(B, C)
      [] k = 67 -> FollowerProcessLEADERINFO(C, B)
      [] k = 68 -> LeaderProcessACKEPOCH(B, C)
      [] OTHER -> FALSE

\* The protocol selects TRUNC here. The "snap" scenario forces the SNAP branch
\* of the same handler from the same state, so its step 69 is not a Next step.
Sync ==
    IF Scenario = "trunc" THEN LeaderSyncFollower(B, C)
    ELSE /\ SendSyncMsgs(B, C, BootstrapZxid, 1, SNAP, FALSE)
         /\ UNCHANGED <<state, currentEpoch, lastProcessed, zabState, acceptedEpoch,
                        lastCommitted, lastSnapshot, initialHistory, electionVars,
                        leadingVoteSet, learners, connecting, electing, ackldRecv, tempMaxEpoch,
                        followerVars, epochLeader, confirmedHistory, electionMsgs, envVars>>

\* C drops (1,1), D ACKs it, and C then logs and ACKs it again.
Resync(k) ==
    CASE k = 69 -> Sync
      [] k = 70 -> FollowerProcessSyncMessage(C, B)
      [] k = 71 -> FollowerProcessPROPOSAL(D, B)
      [] k = 72 -> LeaderProcessACK(B, D)
      [] k = 73 -> FollowerProcessPROPOSALInSync(C, B)
      [] k = 74 -> FollowerProcessNEWLEADER(C, B)
      [] k = 75 -> LeaderProcessACKLD(B, C)
      [] k = 76 -> FollowerProcessUPTODATE(C, B)
      [] k = 77 -> LeaderProcessACK(B, C)
      [] k = 78 -> FollowerProcessCOMMIT(C, B)
      [] OTHER -> FALSE

\* C has elected B but has not connected when it crashes. B's queue holds a packet.
ElectedCrash(k) ==
    CASE k < 17 -> FirstEpoch(k)
      [] k = 17 -> ConnectAndFollowerSendFOLLOWERINFO(B, D)
      [] k = 18 -> NodeCrash(C)
      [] OTHER -> FALSE

ResyncStep ==
    IF Scenario = "elected-crash" THEN ElectedCrash(pc)
    ELSE IF pc < 54 THEN Proposed(pc) ELSE IF pc < 69 THEN Rejoin(pc) ELSE Resync(pc)
ResyncNext == ResyncStep /\ pc' = pc + 1
ResyncSpec == TraceInit /\ [][ResyncNext]_TraceVars /\ WF_TraceVars(ResyncNext)
ResyncCompleted == <>(pc = IF Scenario = "elected-crash" THEN 19 ELSE 79)

Logged(s, txn) == \E k \in DOMAIN history[s] : history[s][k].zxid = txn.zxid
ConfirmedOnQuorum ==
    \A s \in Server : \A k \in DOMAIN confirmedHistory[s] :
        IsQuorum({q \in Server : Logged(q, confirmedHistory[s][k])})

ResyncCheckpoints ==
    Scenario # "elected-crash" =>
        /\ (pc = 69 => Len(history[C]) = 2 /\ history[B][2].ackSid = {B, C})
        /\ (pc = 70 => msgs[B][C][1].mtype = IF Scenario = "trunc" THEN TRUNC ELSE SNAP)
        /\ (pc = 71 => Len(history[C]) = 1)
        /\ (pc = 73 => history[B][2].ackSid = {B, D} /\ BootstrapOnly(B))
        /\ (pc = 79 => ConfirmedSecond(B, <<1,1>>) /\ ConfirmedSecond(C, <<1,1>>))

\* The crash empties C's input queues and leaves every other queue alone.
ClearsOwnQueues ==
    [][Scenario = "elected-crash" /\ pc = 18 =>
          /\ msgs[D][B] # << >>
          /\ msgs' = [s \in Server |-> [msgs[s] EXCEPT ![C] = << >>]]]_vars
====
