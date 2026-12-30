#!/usr/bin/env python3
"""Check candidate GitHub Actions YAML against a policy from the trusted base."""

import json
import re
import subprocess
import sys
from graphlib import TopologicalSorter
from pathlib import Path


WORKFLOW_NAME = re.compile(r"[\w.-]+\.ya?ml", re.ASCII)
JOB_ID = re.compile(r"[a-zA-Z_][a-zA-Z0-9_-]*")
SCOPE = re.compile(r"[a-z][a-z0-9-]*")
ACTION_NAME = re.compile(r"[\w.-]+/[\w.-]+(?:/[\w.-]+)*", re.ASCII)
FULL_SHA = re.compile(r"[0-9a-fA-F]{40}")
LOCKED_SHA = re.compile(r"sha1-[0-9a-f]{40}|sha256-[0-9a-f]{64}")
LOCK_HOST = re.compile(r"github\.com|[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.ghe\.com")
WORKFLOW_PREFIX = ".github/workflows/"
LOCKFILE_NAME = "actions.lock"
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


def read_yaml(path, max_size=None):
    if not path.is_file() or path.is_symlink():
        raise ValueError("expected a regular YAML file")
    with path.open("rb") as stream:
        content = stream.read() if max_size is None else stream.read(max_size + 1)
    if max_size is not None and len(content) > max_size:
        raise ValueError("lockfile exceeds the supported size")
    result = subprocess.run(["yq", "-o=json", ".", "-"], input=content, capture_output=True)
    if result.returncode or result.stderr:
        raise ValueError("invalid or unsupported YAML")
    return mapping(json.loads(result.stdout, object_pairs_hook=unique_mapping))


def lock_pin(value, allow_subpath=False):
    if not isinstance(value, str):
        raise ValueError("expected an Action reference")
    name, _, ref = value.partition("@")
    parts = name.split("/")
    if (not ACTION_NAME.fullmatch(name) or any(part in {".", ".."} for part in parts)
            or (not allow_subpath and len(parts) != 2) or not ref
            or re.search(r"[\s\x00-\x1f\x7f~^:?*\[\\@]|\.\.", ref)
            or ref.endswith(".") or any(not part or part.startswith(".") or part.endswith(".lock")
                                       for part in ref.split("/"))):
        raise ValueError("invalid Action reference")
    return "/".join(parts[:2]).lower() + "@" + ref


def pin_set(values):
    if not isinstance(values, list):
        raise ValueError("expected a sequence of Action pins")
    return {lock_pin(value) for value in values}


def load_lockfile(path):
    try:
        path.lstat()
    except FileNotFoundError:
        return {}, {}
    lock = read_yaml(path, max_size=1 << 20)
    if lock.get("version") != "v0.0.3" or set(lock) - {"version", "workflows", "dependencies"}:
        raise ValueError("unsupported workflow lockfile format")

    dependencies = {}
    for key, entry in mapping(lock.get("dependencies", {})).items():
        pin = lock_pin(key)
        required = {"ref", "commit", "owner_id", "repo_id"}
        if (pin in dependencies or not required <= set(mapping(entry))
                or set(entry) - (required | {"hostname", "uses"})):
            raise ValueError("duplicate pin or unexpected lockfile dependency fields")
        ref = entry["ref"]
        commit = entry["commit"]
        hostname = entry.get("hostname", "github.com")
        if (not isinstance(ref, str) or not ref.strip()
                or not isinstance(commit, str) or not LOCKED_SHA.fullmatch(commit.lower())
                or not isinstance(hostname, str) or not LOCK_HOST.fullmatch(hostname)
                or any(type(entry[field]) is not int or not 0 < entry[field] < 2**63
                       for field in ("owner_id", "repo_id"))):
            raise ValueError("invalid lockfile dependency metadata")
        key_ref = pin.partition("@")[2]
        if re.fullmatch(r"[0-9a-fA-F]{40}|[0-9a-fA-F]{64}", key_ref):
            if commit.partition("-")[2].lower() != key_ref.lower():
                raise ValueError("lockfile commit differs from the full SHA in its pin")
        elif ref != key_ref:
            raise ValueError("lockfile ref differs from its pin")
        dependencies[pin] = pin_set(entry.get("uses", []))

    workflows = {}
    for path, values in mapping(lock.get("workflows", {})).items():
        name = path.removeprefix(WORKFLOW_PREFIX)
        if name == path or not WORKFLOW_NAME.fullmatch(name):
            raise ValueError("invalid workflow path in lockfile")
        workflows[name] = pin_set(values)

    if any(pins - dependencies.keys() for pins in (*workflows.values(), *dependencies.values())):
        raise ValueError("lockfile references a dependency without metadata")
    TopologicalSorter(dependencies).prepare()
    return workflows, dependencies


def transitive_pins(direct, dependencies):
    pending = list(direct)
    seen = set(direct)
    while pending:
        new = dependencies[pending.pop()] - seen
        pending.extend(new)
        seen.update(new)
    return seen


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
    if publish_actions is not None:
        action = step["uses"].partition("@")[0].lower()
        settings = mapping(step.get("with", {}))
        if (action == "actions/cache" or action.startswith("actions/cache/")
                or settings.get("cache") not in (None, "", False, "false")
                or settings.get("package-manager-cache") not in (None, "", False, "false")):
            yield "PUBLISH_CACHE"
        elif action not in publish_actions:
            yield "PUBLISH_ACTION"


def workflow_results(path, policy, lockfile):
    name = path.name
    workflow = read_yaml(path)
    locked_pins = None
    direct_pins = set()
    all_steps_read = True
    if lockfile is not None:
        locked_workflows, dependencies = lockfile
        locked_pins = locked_workflows.get(name)
    defaults = workflow.get("permissions", {})
    if "permissions" not in workflow:
        yield "UNVERIFIED", name, "workflow permissions must be explicit"
    else:
        for rule in permission_violations(defaults, policy["permissions"]):
            yield rule, name, "workflow permissions"

    jobs = mapping(workflow.get("jobs"))
    expected = policy["jobs"]
    if not jobs:
        all_steps_read = False
        yield "UNVERIFIED", name, "workflow has no jobs"
    for job_id, job_policy in expected.items():
        if job_policy["required"] and job_id not in jobs:
            all_steps_read = False
            yield "UNVERIFIED", f"{name}:{job_id}", "required job is missing"

    for job_id, job in jobs.items():
        location = f"{name}:{job_id}"
        if job_id not in expected:
            all_steps_read = False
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
                pin = lock_pin(job["uses"], allow_subpath=True)
                if not FULL_SHA.fullmatch(pin.partition("@")[2]):
                    yield "MUTABLE_REF", location, "reusable workflow"
                raise ValueError("reusable workflows are outside this example")
            steps = job.get("steps")
            if not isinstance(steps, list) or not steps:
                raise ValueError("expected a nonempty steps sequence")
        except ValueError as error:
            all_steps_read = False
            yield "UNVERIFIED", location, str(error)
            continue
        for index, step in enumerate(steps, 1):
            try:
                if "uses" in mapping(step):
                    pin = lock_pin(step["uses"], allow_subpath=True)
                    if locked_pins is not None:
                        direct_pins.add(pin)
                        if pin not in locked_pins:
                            yield "LOCKFILE_MISMATCH", location, f"step {index}: missing workflow pin"
                    elif lockfile is not None and not FULL_SHA.fullmatch(pin.partition("@")[2]):
                        yield "MUTABLE_REF", location, f"step {index}"
                for rule in step_violations(step, job_policy.get("actions")):
                    yield rule, location, f"step {index}"
            except ValueError as error:
                all_steps_read = False
                yield "UNVERIFIED", location, f"step {index}: {error}"
    if (all_steps_read and locked_pins is not None and direct_pins <= locked_pins
            and transitive_pins(direct_pins, dependencies) != locked_pins):
        yield "LOCKFILE_MISMATCH", name, "workflow pins differ from its dependency graph"


def main(policy_path, directory):
    workflows = load_policy(Path(policy_path))
    path = Path(directory)
    if not path.is_dir() or path.is_symlink():
        raise ValueError("expected a directory containing candidate workflow YAML")
    names = {file.name for file in path.iterdir() if file.suffix.lower() in {".yml", ".yaml"}}
    required = {name for name, workflow in workflows.items()
                if any(job["required"] for job in workflow["jobs"].values())}
    checks = set()
    lockfile = None
    try:
        lockfile = load_lockfile(path / LOCKFILE_NAME)
        locked_workflows, dependencies = lockfile
        used = set().union(*locked_workflows.values())
        if locked_workflows.keys() - names or dependencies.keys() - used:
            checks.add("LOCKFILE_MISMATCH")
            print("LOCKFILE_MISMATCH", LOCKFILE_NAME, "stale workflow or dependency entries",
                  file=sys.stderr)
    except (OSError, ValueError) as error:
        print("UNVERIFIED", LOCKFILE_NAME, error, file=sys.stderr)
        checks.add("UNVERIFIED")
    for name in sorted(required | names):
        try:
            if name not in workflows:
                raise ValueError("workflow is missing from the trusted inventory")
            for rule, location, detail in workflow_results(path / name, workflows[name], lockfile):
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
