"""Replay synthetic commit receipts against the tutorial policy."""

import argparse
import json
from pathlib import Path


def violations(receipt, max_age):
    findings = []
    age = receipt["commit_tick"] - receipt["observation_tick"]
    if age < 0 or age > max_age:
        findings.append("CommitWasFresh")
    if receipt["approved_revision"] != receipt["evidence_revision"]:
        findings.append("CommitUsedApprovedEvidence")
    if receipt["quality"] != "ok":
        findings.append("CommitUsedAcceptableEvidence")
    return findings


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=Path)
    parser.add_argument("--max-age", type=int, default=1)
    args = parser.parse_args()
    if args.max_age < 0:
        parser.error("--max-age must be nonnegative")

    failed = False
    with args.trace.open(encoding="utf-8") as trace:
        for line in trace:
            receipt = json.loads(line)
            findings = violations(receipt, args.max_age)
            print(f"{receipt['example']}: {', '.join(findings) or 'pass'}")
            if findings:
                failed = True
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
