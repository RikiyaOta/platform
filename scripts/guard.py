#!/usr/bin/env python3
"""projects.yaml だけを変える PR を、人の確認なしで通してよいか判定する。

必ず main にあるこのファイルを使って判定する（PR のコードは動かさない）。
通せないときは、理由を標準出力に1行ずつ出して終了コード 1 で終わる。
流れと考え方は docs/workflow.md の「自動で通す変更」を参照。

使い方:
  guard.py changes <main のコミット> <PR の head のコミット>
  guard.py policy <main の projects.json> <PR の projects.json>
  guard.py plan <terraform show -json の出力>
"""

import json
import re
import subprocess
import sys

FILE = "projects.yaml"

# 自動で渡してよい権限。ここにない権限を使うときは、人が確認する
ACCOUNT_PERMISSIONS = {
    "Access: Apps Write",
    "D1 Write",
    "Workers KV Storage Write",
    "Workers R2 Storage Write",
    "Workers Scripts Write",
}
ZONE_PERMISSIONS = {
    "rikiyaota.kyoto": {"Cache Settings Write", "DNS Write", "Workers Routes Write", "Zone Read"},
}

GITHUB_KEYS = {
    "description": str,
    "homepage_url": str,
    "visibility": str,
    "required_status_checks": list,
    "access_owner_policy": bool,
}
CLOUDFLARE_KEYS = {"api_tokens": dict, "r2_keys": dict, "token_rotation": int}

# 自動で通してよい plan の動作。delete（作り直しを含む）と forget は通さない
SAFE_ACTIONS = {"no-op", "read", "create", "update"}

PROJECT_NAME = re.compile(r"[a-z0-9][a-z0-9-]*[a-z0-9]")


def git(*args):
    return subprocess.run(["git", *args], check=True, capture_output=True, text=True).stdout


def check_changes(base, head):
    if subprocess.run(["git", "merge-base", "--is-ancestor", base, head]).returncode != 0:
        return ["PR のブランチが最新の main を取り込んでいない"]
    changed = git("diff", "--no-renames", "--name-only", "-z", base, head).split("\0")[:-1]
    if changed != [FILE]:
        return [f"{FILE} 以外の変更がある（または変更がない）"]
    # シンボリックリンクや削除を弾く
    if not git("ls-tree", head, "--", FILE).startswith("100644 blob "):
        return [f"{FILE} が通常のファイルではない"]
    return []


def check_keys(where, value, allowed):
    if not isinstance(value, dict):
        return [f"{where} がマップではない"]
    errors = []
    for key, item in value.items():
        if key not in allowed:
            errors.append(f"{where} に知らない項目がある: {key}")
        # bool は int の一種なので、型を厳密に比べる
        elif type(item) is not allowed[key]:
            errors.append(f"{where}.{key} の型が違う")
    return errors


def check_permissions(where, value, allowed):
    if not isinstance(value, list):
        return [f"{where} がリストではない"]
    return [f"{where} に一覧にない権限がある: {p}" for p in value if not isinstance(p, str) or p not in allowed]


def check_token(where, token):
    errors = check_keys(where, token, {"account": list, "zones": dict})
    if errors:
        return errors
    errors = check_permissions(f"{where}.account", token.get("account", []), ACCOUNT_PERMISSIONS)
    for zone, permissions in token.get("zones", {}).items():
        if zone not in ZONE_PERMISSIONS:
            errors.append(f"{where} に一覧にないゾーンがある: {zone}")
        else:
            errors += check_permissions(f"{where}.zones.{zone}", permissions, ZONE_PERMISSIONS[zone])
    return errors


def check_r2_key(where, name, key, names):
    errors = check_keys(where, key, {"bucket": str, "access": str})
    if errors:
        return errors
    bucket = key.get("bucket", "")
    if not bucket.startswith(f"{name}-") or bucket.endswith("-tfstate"):
        errors.append(f"{where} のバケットがこのプロジェクトのアプリ用バケットではない: {bucket}")
    # 例: プロジェクト rss から、rss-news-site-data に届かないようにする
    if any(other.startswith(f"{name}-") and bucket.startswith(f"{other}-") for other in names):
        errors.append(f"{where} のバケットが別のプロジェクトのものに見える: {bucket}")
    return errors


def check_project(name, project, names):
    if not PROJECT_NAME.fullmatch(name):
        return [f"プロジェクト名が正しくない: {name}"]
    errors = check_keys(name, project, {"github": dict, "cloudflare": dict})
    if errors:
        return errors
    if "github" not in project:
        return [f"{name} に github がない"]

    errors = check_keys(f"{name}.github", project["github"], GITHUB_KEYS)
    if "cloudflare" in project:
        errors += check_keys(f"{name}.cloudflare", project["cloudflare"], CLOUDFLARE_KEYS)
    if errors:
        return errors
    for key, token in project.get("cloudflare", {}).get("api_tokens", {}).items():
        errors += check_token(f"{name}.api_tokens.{key}", token)
    for key, r2_key in project.get("cloudflare", {}).get("r2_keys", {}).items():
        errors += check_r2_key(f"{name}.r2_keys.{key}", name, r2_key, names)
    return errors


def check_loosened(name, old, new):
    """既存のプロジェクトの守りを弱める変更を見つける。"""
    old, new = old["github"], new["github"]
    errors = []
    if old.get("visibility", "public") != new.get("visibility", "public"):
        errors.append(f"{name} の公開範囲が変わる")
    removed = [c for c in old.get("required_status_checks", []) if c not in new.get("required_status_checks", [])]
    if removed:
        errors.append(f"{name} の必須の CI が減る: {', '.join(removed)}")
    return errors


def check_policy(old, new):
    errors = check_keys(FILE, new, {"projects": dict})
    if errors:
        return errors
    if "projects" not in new:
        return [f"{FILE} に projects がない"]
    old, new = old["projects"], new["projects"]
    errors = [f"プロジェクトがなくなる: {name}" for name in old if name not in new]
    for name, project in new.items():
        project_errors = check_project(name, project, new)
        if not project_errors and name in old:
            project_errors = check_loosened(name, old[name], project)
        errors += project_errors
    return errors


def check_plan(plan):
    # 値には秘密が含まれるので、リソースの名前と動作だけを出す
    if plan.get("errored"):
        return ["plan がエラーで終わっている"]
    return [
        f"{change['address']}: {', '.join(change['change']['actions'])}"
        for change in plan.get("resource_changes", [])
        if not set(change["change"]["actions"]) <= SAFE_ACTIONS
    ]


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def main(argv):
    match argv:
        case ["changes", base, head]:
            errors = check_changes(base, head)
        case ["policy", old, new]:
            errors = check_policy(load(old), load(new))
        case ["plan", path]:
            errors = check_plan(load(path))
        case _:
            print(__doc__, file=sys.stderr)
            return 2
    for error in errors:
        # ファイルの中身が混ざるので、改行などを消して1行にする
        print(" ".join(error.split())[:200])
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
