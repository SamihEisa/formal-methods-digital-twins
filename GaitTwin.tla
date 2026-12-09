------------------------------ MODULE GaitTwin ------------------------------
EXTENDS Naturals

CONSTANTS MaxTime, MaxRevision, MaxAge, IgnoreExpiry, IgnoreRevision
VARIABLES now, evidence, approval, activeRevision, receipt

vars == <<now, evidence, approval, activeRevision, receipt>>
Quality == {"ok", "conflict", "uncertain", "unknown"}
Evidence == [rev : 0..MaxRevision, observedAt : 0..MaxTime, quality : Quality]
Receipt == [at : 0..MaxTime, snapshot : Evidence, approvedRev : 0..MaxRevision]
Current(snapshot, time) == snapshot.observedAt <= time /\ time - snapshot.observedAt <= MaxAge

Init ==
    /\ now = 0
    /\ evidence = [rev |-> 0, observedAt |-> 0, quality |-> "unknown"]
    /\ approval = 0
    /\ activeRevision = 0
    /\ receipt = [at |-> 0, snapshot |-> evidence, approvedRev |-> 0]

Tick ==
    /\ now < MaxTime
    /\ now' = now + 1
    /\ UNCHANGED <<evidence, approval, activeRevision, receipt>>

Receive ==
    /\ evidence.rev < MaxRevision
    /\ \E quality \in Quality, observedAt \in 0..now :
           evidence' = [rev |-> evidence.rev + 1,
                        observedAt |-> observedAt, quality |-> quality]
    /\ UNCHANGED <<now, approval, activeRevision, receipt>>

Approve ==
    /\ evidence.rev > activeRevision
    /\ evidence.quality = "ok"
    /\ Current(evidence, now)
    /\ approval' = evidence.rev
    /\ UNCHANGED <<now, evidence, activeRevision, receipt>>

Commit ==
    /\ approval # 0
    /\ evidence.rev > activeRevision
    /\ evidence.quality = "ok"
    /\ (IgnoreExpiry \/ Current(evidence, now))
    /\ (IgnoreRevision \/ approval = evidence.rev)
    /\ activeRevision' = evidence.rev
    /\ receipt' = [at |-> now, snapshot |-> evidence, approvedRev |-> approval]
    /\ approval' = 0
    /\ UNCHANGED <<now, evidence>>

Next == Tick \/ Receive \/ Approve \/ Commit
Spec == Init /\ [][Next]_vars

TypeOK ==
    /\ now \in 0..MaxTime
    /\ evidence \in Evidence
    /\ approval \in 0..MaxRevision
    /\ activeRevision \in 0..MaxRevision
    /\ receipt \in Receipt

CommitWasFresh ==
    IF activeRevision = 0 THEN TRUE ELSE Current(receipt.snapshot, receipt.at)

CommitUsedApprovedEvidence ==
    IF activeRevision = 0 THEN TRUE ELSE receipt.approvedRev = receipt.snapshot.rev

CommitUsedAcceptableEvidence ==
    IF activeRevision = 0 THEN TRUE ELSE receipt.snapshot.quality = "ok"

NoCommit == activeRevision = 0
=============================================================================
