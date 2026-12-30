#!/usr/bin/env python3
"""Check candidate GitHub Actions YAML against a policy from the trusted base."""

import json
import re
import subprocess
import sys
from pathlib import Path


WORKFLOW_NAME = re.compile(r"[\w.-]+\.ya?ml", re.ASCII)
JOB_ID = re.compile(r"[a-zA-Z_][a-zA-Z0-9_-]*")
SCOPE = re.compile(r"[a-z][a-z0-9-]*")
ACTION_NAME = re.compile(r"[\w.-]+/[\w.-]+(?:/[\w.-]+)*", re.ASCII)
ACTION_SHA = re.compile(rf"{ACTION_NAME.pattern}@[0-9a-fA-F]{{40}}", re.ASCII)
LEVEL = {"none": 0, "read": 1, "write": 2}


def unique_mapping(pairs):
    fields = dict(pairs)
    if len(fields) != len(pairs):
        raise ValueError("duplicate mapping key")
    return fields


def mapping(value):
    if not isinstance(value, dict):
        raise ValueError("expected a mapping")
    return value


def fields(value, expected):
    if set(mapping(value)) != expected:
        raise ValueError("unexpected policy fields")


def check_permission_limits(limits, publish=False):
    if any(not SCOPE.fullmatch(scope) or not isinstance(level, str) or level not in LEVEL
           for scope, level in mapping(limits).items()):
        raise ValueError("invalid permission limit")
    oidc_levels = {"none", "write"} if publish else {"none"}
    if limits.get("id-token", "none") not in oidc_levels:
        raise ValueError("only a publish job can allow id-token: write")


def load_policy(path):
    if not path.is_file() or path.is_symlink():
        raise ValueError("expected a regular trusted policy JSON file")
    policy = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_mapping)
    fields(policy, {"workflows"})
    workflows = mapping(policy["workflows"])
    if not workflows:
        raise ValueError("policy must declare workflows")

    required = False
    for name, workflow in workflows.items():
        if not WORKFLOW_NAME.fullmatch(name):
            raise ValueError("invalid workflow filename")
        fields(workflow, {"permissions", "jobs"})
        check_permission_limits(workflow["permissions"])
        jobs = mapping(workflow["jobs"])
        if not jobs:
            raise ValueError("policy must declare jobs for each workflow")
        for job_id, job in jobs.items():
            if not JOB_ID.fullmatch(job_id):
                raise ValueError("invalid job ID")
            publish = mapping(job).get("role") == "publish"
            expected = {"role", "required", "permissions"}
            if publish:
                expected.add("actions")
            fields(job, expected)
            if job["role"] not in ("verify", "build", "publish") or type(job["required"]) is not bool:
                raise ValueError("invalid job role or required flag")
            check_permission_limits(job["permissions"], publish)
            if publish:
                actions = job["actions"]
                if not isinstance(actions, list) or any(
                    not isinstance(action, str) or not ACTION_NAME.fullmatch(action)
                    or action.lower() != action for action in actions
                ) or len(set(actions)) != len(actions):
                    raise ValueError("invalid publish Action list")
            required |= job["required"]
    if not required:
        raise ValueError("policy must declare at least one required job")
    return workflows


def read_workflow(path):
    if not path.is_file() or path.is_symlink():
        raise ValueError("expected a regular workflow file")
    result = subprocess.run(["yq", "-o=json", ".", "-"], input=path.read_bytes(), capture_output=True)
    if result.returncode or result.stderr:
        raise ValueError("invalid or unsupported YAML")
    return mapping(json.loads(result.stdout, object_pairs_hook=unique_mapping))


def permission_violations(grants, limits, publish=False):
    if (not publish and (grants == "write-all"
            or isinstance(grants, dict) and grants.get("id-token") == "write")):
        yield "VERIFY_OIDC"
    if not isinstance(grants, dict) or any(
        not isinstance(grant, str) or grant not in LEVEL
        or LEVEL[grant] > LEVEL[limits.get(scope, "none")]
        for scope, grant in grants.items()
    ):
        yield "PERMISSION_LIMIT"


def step_violations(step, publish_actions=None):
    step = mapping(step)
    if "uses" not in step:
        command = step.get("run")
        if not isinstance(command, str) or not command.strip():
            raise ValueError("expected a run step or Action reference")
        return
    ref = step["uses"]
    if not isinstance(ref, str) or ref.startswith(("./", "docker://")):
        raise ValueError("unsupported Action reference")
    if not ACTION_SHA.fullmatch(ref):
        yield "MUTABLE_REF"
    if publish_actions is not None:
        action = ref.partition("@")[0].lower()
        settings = mapping(step.get("with", {}))
        if (action == "actions/cache" or action.startswith("actions/cache/")
                or settings.get("cache") not in (None, "", False, "false")
                or settings.get("package-manager-cache") not in (None, "", False, "false")):
            yield "PUBLISH_CACHE"
        elif action not in publish_actions:
            yield "PUBLISH_ACTION"


def workflow_results(path, policy):
    name = path.name
    workflow = read_workflow(path)
    defaults = workflow.get("permissions", {})
    if "permissions" not in workflow:
        yield "UNVERIFIED", name, "workflow permissions must be explicit"
    else:
        for rule in permission_violations(defaults, policy["permissions"]):
            yield rule, name, "workflow permissions"

    jobs = mapping(workflow.get("jobs"))
    expected = policy["jobs"]
    if not jobs:
        yield "UNVERIFIED", name, "workflow has no jobs"
    for job_id, job_policy in expected.items():
        if job_policy["required"] and job_id not in jobs:
            yield "UNVERIFIED", f"{name}:{job_id}", "required job is missing"

    for job_id, job in jobs.items():
        location = f"{name}:{job_id}"
        if job_id not in expected:
            yield "UNVERIFIED", location, "job is missing from the trusted inventory"
            continue
        job_policy = expected[job_id]
        publish = job_policy["role"] == "publish"
        try:
            job = mapping(job)
            grants = job.get("permissions", defaults)
            if "permissions" in job or "permissions" in workflow:
                for rule in permission_violations(grants, job_policy["permissions"], publish):
                    yield rule, location, "effective job permissions"
            if "uses" in job:
                for rule in step_violations(job):
                    yield rule, location, "reusable workflow"
                raise ValueError("reusable workflows are outside this example")
            steps = job.get("steps")
            if not isinstance(steps, list) or not steps:
                raise ValueError("expected a nonempty steps sequence")
        except ValueError as error:
            yield "UNVERIFIED", location, str(error)
            continue
        for index, step in enumerate(steps, 1):
            try:
                for rule in step_violations(step, job_policy.get("actions")):
                    yield rule, location, f"step {index}"
            except ValueError as error:
                yield "UNVERIFIED", location, f"step {index}: {error}"


def main(policy_path, directory):
    workflows = load_policy(Path(policy_path))
    path = Path(directory)
    if not path.is_dir() or path.is_symlink():
        raise ValueError("expected a directory containing candidate workflow YAML")
    names = {file.name for file in path.iterdir() if file.suffix.lower() in {".yml", ".yaml"}}
    required = {name for name, workflow in workflows.items()
                if any(job["required"] for job in workflow["jobs"].values())}
    checks = set()
    for name in sorted(required | names):
        try:
            if name not in workflows:
                raise ValueError("workflow is missing from the trusted inventory")
            for rule, location, detail in workflow_results(path / name, workflows[name]):
                print(rule, repr(location), detail, file=sys.stderr)
                checks.add(rule)
        except (OSError, ValueError) as error:
            print("UNVERIFIED", repr(name), error, file=sys.stderr)
            checks.add("UNVERIFIED")

    if "UNVERIFIED" in checks:
        return 20
    if checks:
        return 10
    print("OK workflow policy")
    return 0


if __name__ == "__main__":
    try:
        if len(sys.argv) != 3:
            raise ValueError("expected trusted policy JSON and candidate workflow directory")
        sys.exit(main(sys.argv[1], sys.argv[2]))
    except (OSError, ValueError) as error:
        print("UNVERIFIED", error, file=sys.stderr)
        sys.exit(20)
