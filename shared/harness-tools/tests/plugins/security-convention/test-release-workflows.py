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


class ReleaseWorkflowPolicyTest(unittest.TestCase):
    def check(self, release, verify, code, rules=(), extra=None, policy=POLICY.read_text(),
              workflow_names=("release.yml", "verify.yml")):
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
