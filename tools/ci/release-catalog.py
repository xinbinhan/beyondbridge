"""Keep the download catalog tied to published assets, not the newest release date."""
import argparse
import json
import os
from pathlib import Path
import re
import urllib.request

START = "<!-- BEGIN RELEASE CATALOG -->"
END = "<!-- END RELEASE CATALOG -->"
INDEX_TAG = "stable-downloads"


def api(repo, path, body=None, method=None):
    headers = {"Accept": "application/vnd.github+json", "User-Agent": "Beyond-Bridge-release-catalog"}
    token = os.environ.get("GH_TOKEN")
    if token:
        headers["Authorization"] = "Bearer " + token
    data = None if body is None else json.dumps(body).encode()
    if data is not None:
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(
        f"https://api.github.com/repos/{repo}/{path}", data=data, headers=headers, method=method
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)


def catalog(repo, releases):
    patterns = {
        "android": r"(?:beyondbridge|beyond-bridge)-v(\d+)\.(\d+)\.(\d+)-android-arm64\.apk",
        "darwin": r"(?:beyondbridge|beyond-bridge)-v(\d+)\.(\d+)\.(\d+)-darwin-(?:arm64|amd64)\.pkg",
        "windows": r"(?:beyondbridge|beyond-bridge)-v(\d+)\.(\d+)\.(\d+)-windows-(?:amd64|arm64)-setup\.exe",
        "relay": r"(?:beyondbridge-relay|ldq-remote-relay)-v(\d+)\.(\d+)\.(\d+)-linux-(?:amd64|arm64)",
    }
    chosen = {}
    for release in releases:
        if release["draft"] or release["prerelease"]:
            continue
        for asset in release["assets"]:
            for platform, pattern in patterns.items():
                match = re.fullmatch(pattern, asset["name"])
                if match:
                    version = tuple(map(int, match.groups()))
                    if platform not in chosen or version > chosen[platform][0]:
                        chosen[platform] = (version, release)
    if set(chosen) != set(patterns):
        raise SystemExit("Missing published platform assets; refusing to replace the catalog")

    rows = []
    labels = {"android": "Android 手机", "darwin": "Mac", "windows": "Windows", "relay": "Linux P2P / 中继"}
    for platform in ("android", "darwin", "windows", "relay"):
        version, release = chosen[platform]
        assets = {a["name"]: a["browser_download_url"] for a in release["assets"]}
        ver = ".".join(map(str, version))
        if platform == "android":
            names = [("ARM64 APK", f"beyondbridge-v{ver}-android-arm64.apk")]
        elif platform == "darwin":
            names = [("Apple 芯片 PKG", f"beyondbridge-v{ver}-darwin-arm64.pkg"), ("Intel PKG", f"beyondbridge-v{ver}-darwin-amd64.pkg")]
        elif platform == "windows":
            names = [("x64 安装包", f"beyondbridge-v{ver}-windows-amd64-setup.exe"), ("ARM64 安装包", f"beyondbridge-v{ver}-windows-arm64-setup.exe")]
        else:
            names = [("x86_64 程序", f"beyondbridge-relay-v{ver}-linux-amd64"), ("ARM64 程序", f"beyondbridge-relay-v{ver}-linux-arm64")]
        links = []
        for label, name in names:
            candidates = [name, name.replace("beyondbridge-v", "beyond-bridge-v"), name.replace("beyondbridge-relay-v", "ldq-remote-relay-v")]
            actual = next((n for n in candidates if n in assets), None)
            if actual:
                links.append(f"[{label}]({assets[actual]})")
        links.append(f"[版本说明 / 对应源码]({release['html_url']})")
        rows.append(f"| {labels[platform]} | **v{ver}** | {' · '.join(links)} |")

    base = f"https://github.com/{repo}"
    return "\n".join([
        "### 最新正式版：按设备下载", "",
        "各平台独立更新，版本号不必相同。下表只列已发布的正式安装包，不包含测试版。", "",
        "| 平台 | 推荐版本 | 下载与版本说明 |", "| --- | --- | --- |", *rows, "",
        f"**最新稳定源码只看 [`main`]({base}/tree/main)**；安装包的精确源码请打开相应版本说明，选择该 Release 的标签。`VERSION` 是构建默认值，不代表所有平台的当前版本。", "",
        f"**CentOS 7.x x86_64 离线一键安装**：见[安装指南]({base}/blob/main/docs/INSTALL_RELAY_CENTOS7.md)。它与客户端独立发布，勿把普通 `install.sh` 源码当作包含程序的离线包。", "",
        f"[统一下载入口]({base}/releases/tag/{INDEX_TAG}) · [全部历史 / 测试版本]({base}/releases) · [分支与发布约定]({base}/blob/main/docs/RELEASES.md)",
    ])


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", default=os.environ.get("GITHUB_REPOSITORY", "xinbinhan/beyondbridge"))
    parser.add_argument("--publish-index", action="store_true")
    args = parser.parse_args()
    releases = []
    page = 1
    while True:
        batch = api(args.repo, f"releases?per_page=100&page={page}")
        releases.extend(batch)
        if len(batch) < 100:
            break
        page += 1
    content = catalog(args.repo, releases)
    readme = Path("README.md")
    text = readme.read_text(encoding="utf-8")
    if text.count(START) != 1 or text.count(END) != 1:
        raise SystemExit("README catalog markers missing or duplicated")
    before, rest = text.split(START, 1)
    _, after = rest.split(END, 1)
    readme.write_text(before + START + "\n" + content + "\n" + END + after, encoding="utf-8", newline="\n")
    if args.publish_index:
        existing = next((r for r in releases if r["tag_name"] == INDEX_TAG), None)
        body = {"name": "BB远控｜最新正式版下载入口", "body": content, "draft": False, "prerelease": False, "make_latest": "true"}
        if existing:
            api(args.repo, f"releases/{existing['id']}", body, "PATCH")
        else:
            api(args.repo, "releases", dict(body, tag_name=INDEX_TAG, target_commitish="main"), "POST")
    print("Release catalog refreshed from published assets.")


if __name__ == "__main__":
    main()
