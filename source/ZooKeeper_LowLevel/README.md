# ZooKeeper 3.7 synchronization model

The low-level model has nine safety targets. Installing a snapshot replaces
the follower's local `history` and moves its `lastCommitted` cursor. The delivery
predicates read `confirmedHistory`, which records transaction identities at
leader activation, follower UPTODATE and ordinary commits. If activation loses
its quorum, the node can retain the snapshot for recovery while its confirmed
prefix still ends at the last transaction it delivered.

ZooKeeper 3.7.0's `Learner.shutdown` requests a full database shutdown while
SNAP synchronization is incomplete. `ZooKeeperServer.shutdown(true)` clears
the temporary database so the next load uses persistent history. The model
retains the pre-SNAP history and commit position in `connectInfo.backup` and
restores them when that synchronization is interrupted, including a leader
shutdown affecting its learners. A completed NEWLEADER handshake clears SNAP
mode and retains the synchronized history.

`Learner.syncWithLeader` invokes `truncateLog` without comparing its target with
a provisional in-memory commit index. A failed truncation exits the process;
the model now takes the existing crash transition instead of discarding TRUNC
and continuing to acknowledge NEWLEADER. Taking a replacement snapshot updates
its position even if the replacement history is shorter.

The model deliberately differs from release 3.7.0 in one place. In 3.7.0 the
leader keeps a follower's ACK for an outstanding proposal after TRUNC or SNAP
makes that follower drop it, so the leader can commit a transaction that only a
minority holds and later lose it
([ZOOKEEPER-5143](https://issues.apache.org/jira/browse/ZOOKEEPER-5143)).
`PrefixConsistency` and `Agreement` are false under that behavior. The model
follows the [proposed fix](https://github.com/apache/zookeeper/pull/2521):
`SendSyncMsgs` revokes the learner's ACKs above its synchronization point, and
the learner ACKs those proposals again after it logs them.

Implementation references, pinned to release 3.7.0:
[Learner.java](https://github.com/apache/zookeeper/blob/release-3.7.0/zookeeper-server/src/main/java/org/apache/zookeeper/server/quorum/Learner.java),
[ZooKeeperServer.java](https://github.com/apache/zookeeper/blob/release-3.7.0/zookeeper-server/src/main/java/org/apache/zookeeper/server/ZooKeeperServer.java),
[ZKDatabase.java](https://github.com/apache/zookeeper/blob/release-3.7.0/zookeeper-server/src/main/java/org/apache/zookeeper/server/ZKDatabase.java).

`tests/fixtures/zookeeper_sync/SnapshotRecovery.tla` follows 124 original
transitions from `Init` to an unfinished SNAP. It then exercises leader failure,
follower failure, partition and completion before failure, checking `Spec`,
all nine safety predicates, types and commit-index bounds. Disabling recovery
reproduces the retained-temporary-history defect. These finite regressions do
not establish unbounded safety or complete disk-format fidelity. Proof runs
using the previous model remain historical results and must not be overwritten.

`tests/fixtures/zookeeper_sync/ConfirmedHistoryReplay.tla` replays a
five-voter execution in which a leader loses its activation quorum after a
follower installs its SNAP. It also checks successful activation and a late
joiner's outstanding proposal with COMMIT on either side of UPTODATE.
The regression runs against the source model, the shipped module task and
the isolated PrefixConsistency and Agreement tasks.

`tests/fixtures/zookeeper_sync/ResyncAcks.tla` restarts a follower that has
ACKed an uncommitted proposal and synchronizes it with TRUNC or SNAP. The
proposal must stay uncommitted until a quorum has logged it, and restoring the
3.7.0 behavior must violate that check. The same fixture crashes a follower
that has not yet connected to its leader, using integer server IDs, and checks
that only its own input queues are cleared.
