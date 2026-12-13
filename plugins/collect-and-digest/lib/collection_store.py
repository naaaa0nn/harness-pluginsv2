"""Single-writer collection transactions with redo recovery before every access."""
import fcntl
import json
import os
import subprocess
import tempfile
from contextlib import contextmanager
from pathlib import Path


def atomic_write(path, content):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix='.' + path.name, dir=path.parent)
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as stream:
            stream.write(content)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
        descriptor = os.open(path.parent, os.O_RDONLY)
        try:
            os.fsync(descriptor)
        finally:
            os.close(descriptor)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def guard_dir(path, fail):
    parent = Path(path).resolve()
    while not parent.is_dir():
        parent = parent.parent
    env = dict(os.environ, LC_ALL='C')
    def git(*args):
        try:
            return subprocess.run(['git', '-C', str(parent), *args], capture_output=True,
                                  text=True, timeout=10, env=env)
        except FileNotFoundError:
            fail('storage-check-unavailable: git が見つからない')
        except subprocess.TimeoutExpired:
            fail('storage-check-timeout: Git検査がタイムアウトした')
        except OSError as exc:
            fail('storage-check-unavailable: ' + str(exc))
    top = git('rev-parse', '--show-toplevel')
    if top.returncode == 128 and 'not a git repository' in top.stderr:
        return
    if top.returncode != 0:
        fail('storage-check-failed: rev-parse exit {}'.format(top.returncode))
    ignored = git('check-ignore', '-q', str(Path(path).resolve()) + os.sep)
    if ignored.returncode == 1:
        fail('storage-unprotected: 保存先がgit管理下でgitignoreされていない')
    if ignored.returncode != 0:
        fail('storage-check-failed: check-ignore exit {}'.format(ignored.returncode))


def _apply(root, writes):
    if not isinstance(writes, dict):
        raise ValueError('invalid collection transaction')
    for relative, content in writes.items():
        path = root / relative
        if not isinstance(content, str) or path.resolve().is_relative_to(root.resolve()) is False:
            raise ValueError('collection transaction escapes storage')
        atomic_write(path, content)


@contextmanager
def locked(root):
    root = Path(root)
    root.mkdir(parents=True, exist_ok=True)
    with (root / '.collection.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        journal = root / '.collection-pending.json'
        if journal.exists():
            _apply(root, json.loads(journal.read_text()))
            journal.unlink()
        yield


@contextmanager
def read_snapshot(root):
    """Read published collection data without creating files or replaying writes."""
    root = Path(root)
    try:
        lock = (root / ".collection.lock").open("r")
    except FileNotFoundError:
        yield
        return
    with lock:
        fcntl.flock(lock, fcntl.LOCK_SH)
        if (root / ".collection-pending.json").exists():
            raise ValueError("収集の書き込みが未完了。収集を再実行して回復する")
        yield


def commit(root, writes):
    """Call under locked(); interrupted writes are replayed on next read/write."""
    root = Path(root)
    relative = {str(Path(path).relative_to(root)): content for path, content in writes.items()}
    journal = root / '.collection-pending.json'
    atomic_write(journal, json.dumps(relative, ensure_ascii=False))
    _apply(root, relative)
    journal.unlink()


def append_index(path, entry):
    path = Path(path)
    existing = path.read_text(encoding='utf-8') if path.exists() else ''
    for line in existing.splitlines():
        if line.strip():
            if not isinstance(json.loads(line), dict):
                raise ValueError("invalid collection ledger record: expected object")
    return existing + json.dumps(entry, ensure_ascii=False) + '\n'


def read_note_index(path, *, allow_slack=False):
    try:
        stream = path.open(encoding="utf-8")
    except FileNotFoundError:
        return []
    records = []
    with stream:
        for number, line in enumerate(stream, 1):
            if not line.strip():
                continue
            try:
                record = json.loads(line)
                if allow_slack and isinstance(record, dict) and record.get("source") == "slack" and "bucket" in record:
                    continue
                required = ("ts", "source", "path", "content_hash", "target_date", "source_id")
                if not isinstance(record, dict) or any(
                    not isinstance(record.get(key), str) or not record[key] for key in required
                ):
                    raise ValueError("invalid meeting record")
                note_paths(record)
            except ValueError as exc:
                raise ValueError(f"台帳レコードが不正: {path}:{number}") from exc
            records.append(record)
    return records


def note_paths(record):
    body = Path(record["path"])
    metadata = record.get("metadata", {})
    if not isinstance(metadata, dict):
        raise ValueError("invalid meeting metadata")
    parts = metadata.get("parts", {})
    if not isinstance(parts, dict) or any(
        not isinstance(name, str) or name in ("", ".", "..") or Path(name).name != name
        for name in parts.values()
    ):
        raise ValueError("invalid meeting parts")
    return [body, *(body.parent / name for name in parts.values())]


def canonical_note_id(source_id):
    """台帳のキーを1つに寄せる。

    Notion のページ ID は経路によってハイフン有り（UUID 形式）と無しの
    両方で返る。素の文字列で突き合わせると同じ議事録が別物として二重に
    保存されるため、32桁の16進に見えるものはハイフンを落として小文字化する。
    それ以外の ID（Drive のファイル ID など）はそのまま扱う。
    """
    s = (source_id or "").strip()
    bare = s.replace("-", "").lower()
    if len(bare) == 32 and all(c in "0123456789abcdef" for c in bare):
        return bare
    return s



def note_material_paths(root):
    """Use the last ledger entry for each meeting, irrespective of its date."""
    records = read_note_index(root / "index.jsonl", allow_slack=True)
    latest = {(record["source"], canonical_note_id(record["source_id"])): record for record in records}
    current = {}
    for record in latest.values():
        body, *parts = note_paths(record)
        current[body.resolve()] = (record["target_date"], False)
        for part in parts:
            current[part.resolve()] = (record["target_date"], True)
    archived = {path.resolve() for record in records for path in note_paths(record)} - current.keys()
    return current, archived
