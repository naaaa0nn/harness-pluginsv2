import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[5]
CHECKER = (
    ROOT / "plugins/product-development/security-convention"
    / "skills/automate-security-checks/scripts/check-release-workflows.py"
)
POLICY = CHECKER.with_name("release-workflows.example.json")
SHA = "11bd71901bbe5b1630ceea73d27597364c9af683"
UPDATED_SHA = "3d3c42e5aac5ba805825da76410c181273ba90b1"
RELEASE = f"""on: push
permissions: {{}}
jobs:
  publish:
    permissions:
      id-token: write
    steps:
      - uses: actions/checkout@{SHA}
"""
VERIFY = f"""on: pull_request
permissions:
  contents: read
jobs:
  build:
    steps:
      - uses: actions/checkout@{SHA}
"""
TAG_PIN = "actions/checkout@v4"


def action_metadata(ref="v4", sha=SHA, **extra):
    return {"ref": ref, "commit": f"sha1-{sha}", "owner_id": 1, "repo_id": 2, **extra}


def lockfile(pins, dependencies, workflow="release.yml"):
    return json.dumps({
        "version": "v0.0.3",
        "workflows": {f".github/workflows/{workflow}": pins},
        "dependencies": dependencies,
    })


class ReleaseWorkflowPolicyTest(unittest.TestCase):
    def check(self, release, verify, code, rules=(), extra=None, policy=POLICY.read_text(),
              workflow_names=("release.yml", "verify.yml"), lock=None):
        with tempfile.TemporaryDirectory() as temp:
            trusted_policy = Path(temp) / "policy.json"
            if policy is not None:
                trusted_policy.write_text(policy)
            candidate = Path(temp) / "candidate"
            candidate.mkdir()
            if release is not None:
                (candidate / workflow_names[0]).write_text(release)
            (candidate / workflow_names[1]).write_text(verify)
            if extra:
                (candidate / "extra.yaml").write_text(extra)
            if lock is not None:
                (candidate / "actions.lock").write_text(lock)

            # Both the executable and the policy come from the trusted checkout.
            (candidate / CHECKER.name).write_text("raise SystemExit(0)\n")
            (candidate / trusted_policy.name).write_text('{"workflows":{}}')
            result = subprocess.run(
                [sys.executable, str(CHECKER), str(trusted_policy), str(candidate)], cwd=candidate,
                capture_output=True, text=True, check=False,
            )

        self.assertEqual(result.returncode, code, result.stderr)
        self.assertEqual(
            {line.split()[0] for line in result.stderr.splitlines()},
            set(rules),
            result.stderr,
        )

    def test_safe_sha_update(self):
        self.check(RELEASE, VERIFY, 0)
        self.check(RELEASE.replace(SHA, UPDATED_SHA), VERIFY, 0)

    def test_tag_locked_for_this_workflow(self):
        release = RELEASE.replace(SHA, "v4")
        tagged = lockfile([TAG_PIN], {TAG_PIN: action_metadata()})
        self.check(release, VERIFY, 0, lock=tagged)
        self.check(release.replace("actions/checkout", "Actions/Checkout"), VERIFY, 0, lock=tagged)
        other_workflow = lockfile([TAG_PIN], {TAG_PIN: action_metadata()}, workflow="verify.yml")
        self.check(release, VERIFY.replace(SHA, "v4"), 10, ("MUTABLE_REF",), lock=other_workflow)

    def test_lock_matches_subaction_and_declared_transitive_pins(self):
        pin = "actions/cache@v4"
        release = RELEASE.replace(SHA, "v4")
        verify = VERIFY.replace(f"actions/checkout@{SHA}", "Actions/Cache/restore@v4")
        contents = json.loads(lockfile([TAG_PIN, pin], {
            TAG_PIN: action_metadata(uses=[pin]),
            pin: action_metadata(),
        }))
        contents["workflows"][".github/workflows/verify.yml"] = [pin]
        self.check(release, verify, 0, lock=json.dumps(contents))
        contents["workflows"][".github/workflows/release.yml"] = [TAG_PIN]
        self.check(release, verify, 10, ("LOCKFILE_MISMATCH",), lock=json.dumps(contents))

    def test_lock_rejects_missing_mismatched_and_stale_pins(self):
        release = RELEASE.replace(SHA, "v4")
        wrong_pin = "actions/checkout@V4"
        cases = [
            (lockfile([], {}), 10, "LOCKFILE_MISMATCH"),
            (lockfile([TAG_PIN], {}), 20, "UNVERIFIED"),
            (lockfile([TAG_PIN], {TAG_PIN: action_metadata(ref="v3")}), 20, "UNVERIFIED"),
            (lockfile([wrong_pin], {wrong_pin: action_metadata(ref="V4")}), 10, "LOCKFILE_MISMATCH"),
            (lockfile([TAG_PIN], {TAG_PIN: action_metadata()}, workflow="gone.yml"),
             10, "LOCKFILE_MISMATCH", "MUTABLE_REF"),
            (lockfile([TAG_PIN], {TAG_PIN: action_metadata(uses=[TAG_PIN])}), 20, "UNVERIFIED"),
        ]
        for contents, code, *rules in cases:
            with self.subTest(contents=contents):
                self.check(release, VERIFY, code, rules, lock=contents)
        self.check(RELEASE.replace(f"      - uses: actions/checkout@{SHA}", "      - run: 'true'"),
                   VERIFY, 10, ("LOCKFILE_MISMATCH",),
                   lock=lockfile([TAG_PIN], {TAG_PIN: action_metadata()}))

    def test_lock_cannot_override_full_sha_or_authorize_reusable_workflow(self):
        sha_pin = f"actions/checkout@{SHA}"
        self.check(RELEASE, VERIFY, 0, lock=lockfile([sha_pin], {sha_pin: action_metadata()}))
        self.check(RELEASE, VERIFY, 20, ("UNVERIFIED",),
                   lock=lockfile([sha_pin], {sha_pin: action_metadata(sha=UPDATED_SHA)}))
        reusable = VERIFY.split("    steps:")[0] + "    uses: actions/checkout/.github/workflows/check.yml@v4\n"
        self.check(RELEASE, reusable, 20, ("MUTABLE_REF", "UNVERIFIED"),
                   lock=lockfile([TAG_PIN], {TAG_PIN: action_metadata()}, workflow="verify.yml"))

    def test_malformed_lockfile_is_unverified_and_preserves_other_findings(self):
        release = RELEASE.replace(SHA, "v4")
        good = lockfile([TAG_PIN], {TAG_PIN: action_metadata()})
        for contents in ("", "version: [", good.replace("v0.0.3", "v0.0.4"),
                         good.replace(f"sha1-{SHA}", "sha1-abcd"),
                         good.replace('"owner_id": 1', '"owner_id": 0'),
                         'version: v0.0.3\nversion: v0.0.3\n'):
            with self.subTest(contents=contents):
                self.check(release, VERIFY.replace("contents: read", "contents: write"),
                           20, ("UNVERIFIED", "PERMISSION_LIMIT"), lock=contents)

    def test_each_policy_violation(self):
        cases = [
            (RELEASE + f"      - uses: actions/cache/restore@{SHA}\n", VERIFY, ("PUBLISH_CACHE",)),
            (RELEASE + "        with: {package-manager-cache: '${{ inputs.use_cache }}'}\n",
             VERIFY, ("PUBLISH_CACHE",)),
            (RELEASE, VERIFY.replace("contents: read", "id-token: write"),
             ("VERIFY_OIDC", "PERMISSION_LIMIT")),
            (RELEASE.replace(SHA, "v4"), VERIFY, ("MUTABLE_REF",)),
            (RELEASE, VERIFY.replace("contents: read", "contents: write"), ("PERMISSION_LIMIT",)),
            (RELEASE.replace("actions/checkout", "other/publisher"), VERIFY, ("PUBLISH_ACTION",)),
            (RELEASE, VERIFY.replace("    steps:", "    permissions: write-all\n    steps:"),
             ("VERIFY_OIDC", "PERMISSION_LIMIT")),
        ]
        for release, verify, rules in cases:
            with self.subTest(rules=rules):
                self.check(release, verify, 10, rules)

    def test_unverified(self):
        self.check(None, VERIFY, 20, ("UNVERIFIED",))
        self.check(RELEASE, "jobs: [", 20, ("UNVERIFIED",))
        self.check(RELEASE, VERIFY, 20, ("UNVERIFIED",), extra=VERIFY)
        self.check(RELEASE, VERIFY.replace("  build:", "  renamed:"), 20, ("UNVERIFIED",))
        self.check(RELEASE, VERIFY.replace("  contents: read", "  contents: write\n  contents: read"),
                   20, ("UNVERIFIED",))

    def test_unverified_keeps_violations(self):
        self.check(RELEASE.replace(SHA, "v4"), "jobs: [", 20, ("MUTABLE_REF", "UNVERIFIED"))

    def test_trusted_policy_describes_different_workflows_and_jobs(self):
        policy = json.dumps({"workflows": {
            "deliver.yaml": {
                "permissions": {},
                "jobs": {"ship": {"role": "publish", "required": True,
                                  "permissions": {"id-token": "write"}, "actions": ["other/publisher"]}},
            },
            "inspect.yaml": {
                "permissions": {"contents": "read"},
                "jobs": {"lint": {"role": "verify", "required": True, "permissions": {}}},
            },
        }})
        release = RELEASE.replace("  publish:", "  ship:").replace("actions/checkout", "other/publisher")
        verify = VERIFY.replace("  build:", "  lint:")
        names = ("deliver.yaml", "inspect.yaml")
        self.check(release, verify, 10, ("PERMISSION_LIMIT",), policy=policy, workflow_names=names)
        self.check(release, verify.replace("    steps:", "    permissions: {}\n    steps:"), 0,
                   policy=policy, workflow_names=names)

    def test_missing_or_invalid_policy_is_unverified(self):
        for policy in (None, "{", '{"workflows":{}}', '{"workflows":{},"workflows":{}}',
                       POLICY.read_text().replace('"id-token": "write"', '"id-token": "admin"')):
            with self.subTest(policy=policy):
                self.check(RELEASE, VERIFY, 20, ("UNVERIFIED",), policy=policy)


if __name__ == "__main__":
    unittest.main()
