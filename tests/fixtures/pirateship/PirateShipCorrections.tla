---- MODULE PirateShipCorrections ----
\* Executions that violate a target when protocol-corrections.json is not applied,
\* and one that audits a batch on the fast path after a view change.
EXTENDS PirateShipProof
VARIABLE phase
CONSTANT Scenario

\* The batch committed in view 2 is on a branch without a QC from view 2, so
\* leader 3 prefers replica 1's branch, whose highest QC is from view 1.
CommitPrefix == <<
    <<"send",0,1>>, <<"entries",1,0>>, <<"entries",2,0>>, <<"vote",0,1>>, <<"vote",0,2>>, <<"send",0,2>>,
    <<"timeout",1>>, <<"timeout",2>>, <<"timeout",3>>, <<"lead",1,2>>,
    <<"newview",2,1>>, <<"newview",3,1>>, <<"vote",1,2>>, <<"vote",1,3>>, <<"send",1,1>>,
    <<"timeout",0>>, <<"timeout",0>>, <<"timeout",2>>, <<"timeout",3>>, <<"discard",2,0>>, <<"lead",2,0>>,
    <<"newview",0,2>>, <<"newview",3,2>>, <<"vote",2,0>>, <<"vote",2,3>>,
    <<"timeout",1>>, <<"timeout",1>>, <<"timeout",2>>, <<"timeout",3>>, <<"discard",3,1>>, <<"lead",3,1>> >>
CommitRollback == CommitPrefix \o << <<"newview",2,3>> >>
CommitConflict == CommitPrefix \o <<
    <<"timeout",0>>, <<"newview",1,3>>, <<"newview",0,3>>, <<"discard",3,0>>, <<"vote",3,1>>, <<"vote",3,0>> >>

\* The same mechanism with every QC formed in view 1 or later.
CommitAfterView0 == <<
    <<"timeout",0>>, <<"timeout",1>>, <<"timeout",2>>, <<"timeout",3>>, <<"lead",1,2>>,
    <<"newview",2,1>>, <<"newview",3,1>>, <<"vote",1,2>>, <<"vote",1,3>>, <<"send",1,2>>,
    <<"timeout",0>>, <<"timeout",2>>, <<"timeout",3>>, <<"lead",2,3>>,
    <<"newview",0,2>>, <<"newview",3,2>>, <<"vote",2,0>>, <<"vote",2,3>>, <<"send",2,1>>,
    <<"timeout",1>>, <<"timeout",1>>, <<"timeout",0>>, <<"timeout",3>>, <<"discard",3,1>>, <<"lead",3,1>>,
    <<"newview",1,3>>, <<"newview",0,3>>, <<"vote",3,1>>, <<"vote",3,0>>,
    <<"timeout",2>>, <<"timeout",2>>, <<"timeout",1>>, <<"timeout",0>>, <<"discard",0,2>>, <<"discard",0,1>>,
    <<"lead",0,2>>, <<"newview",2,0>>, <<"newview",1,0>>, <<"vote",0,2>>, <<"vote",0,1>> >>

\* Leader 3 of view 3 audits a branch through a QC from view 1, and leader 0 of
\* view 4 audits a conflicting one through a QC from view 2. Leader 1 of view 5
\* prefers the branch with a QC from view 3, so replica 0 loses its audited batch.
AuditRollback == <<
    <<"send",0,1>>, <<"entries",1,0>>, <<"entries",2,0>>, <<"vote",0,1>>, <<"vote",0,2>>, <<"send",0,2>>,
    <<"timeout",1>>, <<"timeout",2>>, <<"timeout",3>>, <<"lead",1,1>>,
    <<"newview",2,1>>, <<"newview",3,1>>, <<"vote",1,2>>, <<"vote",1,3>>, <<"send",1,1>>,
    <<"timeout",0>>, <<"timeout",0>>, <<"timeout",2>>, <<"timeout",3>>, <<"discard",2,0>>, <<"lead",2,0>>,
    <<"newview",0,2>>, <<"newview",3,2>>, <<"vote",2,0>>, <<"vote",2,3>>, <<"send",2,1>>,
    <<"timeout",0>>, <<"timeout",1>>, <<"timeout",1>>, <<"timeout",3>>, <<"discard",3,0>>, <<"discard",3,1>>,
    <<"lead",3,1>>, <<"newview",0,3>>, <<"newview",1,3>>, <<"vote",3,0>>, <<"vote",3,1>>, <<"send",3,1>>,
    <<"timeout",0>>, <<"timeout",1>>, <<"timeout",2>>, <<"timeout",2>>, <<"discard",0,2>>, <<"discard",0,1>>,
    <<"lead",0,2>>, <<"discard",1,0>>, <<"newview",1,0>>, <<"newview",2,0>>,
    <<"vote",0,1>>, <<"vote",0,2>>,
    <<"timeout",1>>, <<"timeout",2>>, <<"timeout",3>>, <<"timeout",3>>, <<"discard",1,2>>, <<"discard",1,3>>,
    <<"lead",1,3>>, <<"newview",0,1>> >>

\* Replica 4 votes for an equivocated batch, but the leader counts the vote for
\* its own batch. Replica 0 then audits a batch that replica 4 never received.
EquivocatedVote == <<
    <<"send",5,2>>, <<"equivocate",5,4>>,
    <<"entries",0,5>>, <<"entries",1,5>>, <<"entries",2,5>>, <<"entries",3,5>>, <<"entries",4,5>>,
    <<"vote",5,0>>, <<"vote",5,1>>, <<"vote",5,2>>, <<"vote",5,3>>, <<"vote",5,4>>, <<"send",5,2>>, <<"entries",0,5>>,
    <<"timeout",1>>, <<"timeout",2>>, <<"timeout",3>>, <<"timeout",4>>, <<"lead",1,4>>, <<"timeout",0>>, <<"newview",0,1>> >>

\* Unanimous votes in view 1 audit batch 2, whose QC has no second QC over it.
FastAudit == <<
    <<"timeout",0>>, <<"timeout",1>>, <<"timeout",2>>, <<"timeout",3>>, <<"lead",1,1>>,
    <<"newview",0,1>>, <<"newview",2,1>>, <<"newview",3,1>>, <<"vote",1,0>>, <<"vote",1,2>>, <<"vote",1,3>>, <<"send",1,1>>,
    <<"entries",0,1>>, <<"entries",2,1>>, <<"entries",3,1>>, <<"vote",1,0>>, <<"vote",1,2>>, <<"vote",1,3>>, <<"send",1,2>>,
    <<"entries",0,1>> >>

Steps ==
    CASE Scenario = "CommitRollback" -> CommitRollback
      [] Scenario = "CommitConflict" -> CommitConflict
      [] Scenario = "CommitAfterView0" -> CommitAfterView0
      [] Scenario = "AuditRollback" -> AuditRollback
      [] Scenario = "EquivocatedVote" -> EquivocatedVote
      [] Scenario = "FastAudit" -> FastAudit

\* Leader r adopts the branch of replica s and uses every pending view change.
Lead(r, s) ==
    /\ BecomeLeader(r)
    /\ Front(branch'[r]) = Head(network[r][s]).branch
    /\ \A n \in R : \A m \in Range(network'[r][n]) : m.type = "ViewChange" => m.view # view[r]

\* The first element names the action, the second is the acting replica.
Do(s) ==
    CASE s[1] = "send" -> SendEntries(s[2]) /\ Last(branch'[s[2]]).tx = <<s[3]>>
      [] s[1] = "entries" -> ReceiveEntries(s[2], s[3])
      [] s[1] = "vote" -> ReceiveVote(s[2], s[3])
      [] s[1] = "timeout" -> Timeout(s[2])
      [] s[1] = "lead" -> Lead(s[2], s[3])
      [] s[1] = "newview" -> ReceiveNewView(s[2], s[3])
      [] s[1] = "discard" -> DiscardMessages /\ network'[s[2]][s[3]] # network[s[2]][s[3]]
      [] s[1] = "equivocate" -> ByzLeaderEquivocate(s[2]) /\ network'[s[3]][s[2]] # network[s[3]][s[2]]

Start == Init /\ leader[IF BR = {} THEN 0 ELSE 5] /\ phase = 1
Continue ==
    \/ phase \in DOMAIN Steps /\ Do(Steps[phase]) /\ phase' = phase + 1
    \/ phase = Len(Steps) + 1 /\ UNCHANGED <<vars, phase>>

CorrectionSpec == Start /\ [][Continue]_<<vars, phase>> /\ WF_<<vars, phase>>(Continue)

Allowed == Init /\ [][Next]_vars
Completion == <> (phase = Len(Steps) + 1)
FastPathAudits ==
    Scenario = "FastAudit" /\ phase = Len(Steps) + 1 =>
        auditIndex[0] = 2 /\ HighestQCOverQC(branch[0]) = 1
====
