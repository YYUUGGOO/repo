#!/usr/bin/env python3
"""Generates the APT repository that GitHub Pages serves from docs/.

Subcommands:
  scan [docs]                 regenerate Packages*, Release, InRelease/Release.gpg, index.html
                              and every depiction page under docs/depictions/
  add-deb <deb> [docs]        copy a package into docs/debs/. An existing file with the same
                              name is kept if its contents match, and refused if they differ
  same-content <a.deb> <b.deb>  exit 0 if both packages have identical contents and control

Standard library only, plus dpkg-deb and dpkg-scanpackages (Homebrew dpkg) for the scan.
Output is deterministic: stanzas are sorted, gzip has no timestamp, and compressors are fixed.
Signing happens only when REPO_GPG_KEY is set. Otherwise stale InRelease and Release.gpg are removed.
"""

import bz2
import gzip
import hashlib
import html
import lzma
import os
import re
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime, timezone

REPO_URL = "https://yyuuggoo.github.io/repo/"
ORIGIN = "yuugo's Repo"
ARCHITECTURES_ALWAYS = ["appletvos-arm64", "iphoneos-arm", "iphoneos-arm64"]
FORBIDDEN_PREFIX = "com.example."
CANONICAL_FIELDS = {name.lower(): name for name in [
    "Package", "Name", "Version", "Architecture", "Author", "Maintainer", "Section", "Depends",
    "Installed-Size", "Description", "Icon", "Depiction", "SileoDepiction", "Filename", "Size",
    "MD5sum", "SHA1", "SHA256"]}


def fail(message, code=1):
    print(f"repo_index.py: {message}", file=sys.stderr)
    sys.exit(code)


def run(args, cwd=None):
    result = subprocess.run(args, cwd=cwd, capture_output=True, text=True)
    if result.returncode != 0:
        fail(f"{args[0]} failed: {result.stderr.strip() or result.stdout.strip()}")
    return result.stdout


def file_digests(path):
    md5 = hashlib.md5()
    sha256 = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            md5.update(chunk)
            sha256.update(chunk)
    return md5.hexdigest(), sha256.hexdigest(), os.path.getsize(path)


def parse_stanzas(text):
    stanzas = []
    for block in re.split(r"\n\s*\n", text.strip("\n")):
        if block.strip():
            fields = {}
            key = None
            for line in block.split("\n"):
                if line.startswith((" ", "\t")) and key:
                    fields[key] += "\n" + line
                elif ":" in line:
                    key, value = line.split(":", 1)
                    fields[key] = value.lstrip()
            stanzas.append(fields)
    return stanzas


def version_key(version):
    # Stable textual order for the generated file. Versions of one package are sorted as strings.
    return version


def render_stanza(fields):
    order = ["Package", "Name", "Version", "Architecture", "Author", "Maintainer", "Section",
             "Depends", "Installed-Size", "Description", "Icon", "Depiction", "SileoDepiction"]
    keys = [k for k in order if k in fields] + sorted(k for k in fields if k not in order)
    return "\n".join(f"{k}: {fields[k]}" if not fields[k].startswith("\n") else f"{k}:{fields[k]}"
                     for k in keys) + "\n"


def scan_debs(docs):
    debs_dir = os.path.join(docs, "debs")
    os.makedirs(debs_dir, exist_ok=True)
    debs = sorted(f for f in os.listdir(debs_dir) if f.endswith(".deb"))
    if not debs:
        return []
    text = run(["dpkg-scanpackages", "-m", "debs", "/dev/null"], cwd=docs)
    stanzas = parse_stanzas(text)
    result = []
    for fields in stanzas:
        # dpkg-scanpackages lower-cases unknown field names (for example SileoDepiction). Restore
        # the canonical spelling so clients that match field names exactly still work.
        for key in list(fields):
            canonical = CANONICAL_FIELDS.get(key.lower())
            if canonical and canonical != key:
                fields[canonical] = fields.pop(key)
        filename = fields.get("Filename", "")
        if filename.startswith("debs/"):
            filename = "./" + filename
        fields["Filename"] = filename
        if fields.get("Package", "").startswith(FORBIDDEN_PREFIX):
            fail(f"refusing to publish {fields['Package']}: {FORBIDDEN_PREFIX} ids are samples")
        result.append(fields)
    result.sort(key=lambda f: (f["Package"], version_key(f["Version"]), f["Architecture"]))
    return result


def write_packages(docs, stanzas):
    body = "".join(render_stanza(s) + "\n" for s in stanzas)
    raw = body.encode("utf-8")
    files = {
        "Packages": raw,
        "Packages.gz": gzip.compress(raw, compresslevel=9, mtime=0),
        "Packages.bz2": bz2.compress(raw, compresslevel=9),
        "Packages.xz": lzma.compress(raw, format=lzma.FORMAT_XZ, preset=9),
    }
    for name, data in files.items():
        with open(os.path.join(docs, name), "wb") as handle:
            handle.write(data)
    return files


def write_release(docs, stanzas, package_files):
    architectures = sorted(set(ARCHITECTURES_ALWAYS) | {s["Architecture"] for s in stanzas if "Architecture" in s})
    stamp = datetime.now(timezone.utc).strftime("%a, %d %b %Y %H:%M:%S UTC")
    lines = [
        f"Origin: {ORIGIN}",
        f"Label: {ORIGIN}",
        "Suite: stable",
        "Codename: yuugo",
        "Version: 1.0",
        f"Architectures: {' '.join(architectures)}",
        "Components: main",
        "Description: Tweaks by yuugo for jailbroken Apple TVs and iOS devices.",
        f"Date: {stamp}",
    ]
    lines.append("MD5Sum:")
    for name, data in package_files.items():
        lines.append(f" {hashlib.md5(data).hexdigest()} {len(data)} {name}")
    lines.append("SHA256:")
    for name, data in package_files.items():
        lines.append(f" {hashlib.sha256(data).hexdigest()} {len(data)} {name}")
    release_path = os.path.join(docs, "Release")
    with open(release_path, "w", encoding="utf-8") as handle:
        handle.write("\n".join(lines) + "\n")
    return release_path


def sign_release(docs, release_path):
    inrelease = os.path.join(docs, "InRelease")
    release_gpg = os.path.join(docs, "Release.gpg")
    key = os.environ.get("REPO_GPG_KEY", "").strip()
    if not key:
        for stale in (inrelease, release_gpg):
            if os.path.exists(stale):
                os.remove(stale)
        return "unsigned (REPO_GPG_KEY not set; stale signatures removed)"
    run(["gpg", "--batch", "--yes", "-u", key, "--clearsign", "-o", inrelease, release_path])
    run(["gpg", "--batch", "--yes", "-u", key, "-abs", "-o", release_gpg, release_path])
    return f"signed with REPO_GPG_KEY ({key})"


def package_info(stanzas):
    latest = {}
    for s in stanzas:
        name = s["Package"]
        if name not in latest or s["Version"] > latest[name]["Version"]:
            latest[name] = s
    return latest


def md_to_html(text):
    out = []
    in_list = False
    para = []

    def flush_para():
        if para:
            out.append("<p>" + html.escape(" ".join(para)) + "</p>")
            para.clear()

    for raw in text.splitlines():
        line = raw.rstrip()
        if line.startswith("## "):
            flush_para()
            if in_list:
                out.append("</ul>")
                in_list = False
            out.append("<h2>" + html.escape(line[3:]) + "</h2>")
        elif line.startswith("- "):
            flush_para()
            if not in_list:
                out.append("<ul>")
                in_list = True
            out.append("<li>" + html.escape(line[2:]) + "</li>")
        elif not line.strip():
            flush_para()
            if in_list:
                out.append("</ul>")
                in_list = False
        else:
            if in_list:
                out.append("</ul>")
                in_list = False
            para.append(line.strip())
    flush_para()
    if in_list:
        out.append("</ul>")
    return "\n".join(out)


PAGE_STYLE = """
.header { display: flex; align-items: center; gap: 18px; }
.header h1 { margin: 0; }
.header p { margin: 4px 0 0; }
img.app-icon { width: 88px; height: 88px; border-radius: 20px; flex: 0 0 88px; }
.card.shot { padding: 0; overflow: hidden; background: transparent; box-shadow: none; }
:root { color-scheme: light dark; }
body { margin: 0; font: 17px/1.5 -apple-system, system-ui, sans-serif; background: #f5f5f7; color: #1d1d1f; }
main { max-width: 760px; margin: 0 auto; padding: 40px 24px 64px; }
h1 { font-size: 32px; margin: 0 0 8px; }
h2 { font-size: 22px; margin: 32px 0 12px; }
p.lead { color: #515154; margin: 0 0 24px; }
.card { background: #fff; border-radius: 14px; padding: 20px 22px; margin: 16px 0; box-shadow: 0 1px 2px rgba(0,0,0,.06); }
code, .address { font: 15px/1.4 ui-monospace, SFMono-Regular, Menlo, monospace; word-break: break-all; }
.address { display: block; padding: 12px 14px; background: #f0f0f3; border-radius: 10px; margin: 10px 0 14px; }
button, .button { font: inherit; border: 0; border-radius: 10px; padding: 10px 16px; background: #0071e3; color: #fff;
  text-decoration: none; display: inline-block; cursor: pointer; margin: 4px 8px 4px 0; }
button.secondary { background: #e8e8ed; color: #1d1d1f; }
ol li, ul li { margin: 4px 0; }
.pkg h3 { margin: 0 0 4px; font-size: 19px; }
.muted { color: #6e6e73; font-size: 15px; }
a { color: #0066cc; }
.pkg img.icon { width: 56px; height: 56px; border-radius: 12px; float: left; margin: 0 14px 0 0; }
@media (prefers-color-scheme: dark) {
  body { background: #000; color: #f5f5f7; }
  .card { background: #1c1c1e; box-shadow: none; }
  .address { background: #2c2c2e; }
  p.lead, .muted { color: #a1a1a6; }
  button.secondary { background: #3a3a3c; color: #f5f5f7; }
  a { color: #64b5ff; }
}
"""


def write_index(docs, stanzas):
    latest = package_info(stanzas)
    rows = []
    for name in sorted(latest):
        s = latest[name]
        title = html.escape(s.get("Name", name))
        desc = html.escape(s.get("Description", "").split("\n")[0])
        version = html.escape(s["Version"])
        depiction_dir = os.path.join(docs, "depictions", name)
        link = ""
        if os.path.exists(os.path.join(depiction_dir, "index.html")):
            link = f'<a href="depictions/{html.escape(name)}/">Details</a>'
        icon = ""
        if os.path.exists(os.path.join(depiction_dir, "icon.png")):
            icon = f'<img class="icon" src="depictions/{html.escape(name)}/icon.png" alt="">'
        rows.append(f'<div class="card pkg">{icon}<h3>{title} <span class="muted">{version}</span></h3>'
                    f'<p class="muted">{desc}</p>{link}</div>')
    if not rows:
        rows.append('<div class="card"><p class="muted">No packages yet.</p></div>')
    purepkg_link = "purepkg://addrepo/" + REPO_URL
    page = f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>yuugo's Repo</title>
<link rel="icon" href="RepoIcon.png">
<style>{PAGE_STYLE}</style>
</head>
<body>
<main>
<h1>yuugo's Repo</h1>
<p class="lead">Tweaks by yuugo for jailbroken Apple TVs and iOS devices. Add this address in your package manager.</p>

<section class="card">
<h2 style="margin-top:0">Repository address</h2>
<code class="address" id="repo-url">{REPO_URL}</code>
<button id="copy" type="button">Copy address</button>
<a class="button secondary" href="{html.escape(purepkg_link)}">Add to PurePKG</a>
<h2>Add it in PurePKG</h2>
<ol>
<li>Copy the address above.</li>
<li>In PurePKG, open Browse and choose Add Repo.</li>
<li>Paste the address and confirm.</li>
</ol>
</section>

<h2>Packages</h2>
{''.join(rows)}

<h2>Compatibility</h2>
<p class="muted">Packages in this repo are built for tvOS (appletvos-arm64). Tested on tvOS 26.6.1, Apple TV HD, palera1n (rootful) with ElleKit. Rootless is not tested.</p>
</main>
<script>
(function () {{
  var button = document.getElementById('copy');
  var text = document.getElementById('repo-url').textContent;
  button.addEventListener('click', function () {{
    function done(ok) {{ button.textContent = ok ? 'Copied' : 'Copy failed'; setTimeout(function () {{ button.textContent = 'Copy address'; }}, 1600); }}
    if (navigator.clipboard && navigator.clipboard.writeText) {{
      navigator.clipboard.writeText(text).then(function () {{ done(true); }}, function () {{ done(false); }});
    }} else {{
      done(false);
    }}
  }});
}})();
</script>
</body>
</html>
"""
    with open(os.path.join(docs, "index.html"), "w", encoding="utf-8") as handle:
        handle.write(page)


def depiction_json(name, info, details, changelog, screenshot_url):
    tabs = [{
        "class": "DepictionStackView",
        "tabname": "Details",
        "views": [
            {"class": "DepictionMarkdownView", "markdown": details},
        ] + ([{"class": "DepictionScreenshotsView", "itemCornerRadius": 12, "itemSize": "{320, 180}",
              "screenshots": [{"url": screenshot_url, "accessibilityText": f"{info.get('Name', name)} on the Apple TV screensaver"}]}]
           if screenshot_url else []),
    }, {
        "class": "DepictionStackView",
        "tabname": "Changelog",
        "views": [{"class": "DepictionMarkdownView", "markdown": changelog}],
    }]
    return {"class": "DepictionTabView", "tabs": tabs}


def write_depictions(docs, stanzas):
    latest = package_info(stanzas)
    base = os.path.join(docs, "depictions")
    if not os.path.isdir(base):
        return []
    written = []
    import json
    for name in sorted(os.listdir(base)):
        folder = os.path.join(base, name)
        details_path = os.path.join(folder, "details.md")
        if not os.path.isdir(folder) or not os.path.exists(details_path):
            continue
        if name not in latest:
            fail(f"depiction for {name} has no matching package in the repo")
        info = latest[name]
        with open(details_path, encoding="utf-8") as handle:
            details = handle.read()
        changelog_path = os.path.join(folder, "changelog.md")
        changelog = ""
        if os.path.exists(changelog_path):
            with open(changelog_path, encoding="utf-8") as handle:
                changelog = handle.read()
        has_shot = os.path.exists(os.path.join(folder, "screenshot.png"))
        shot_url = f"{REPO_URL}depictions/{name}/screenshot.png" if has_shot else None
        page_path = os.path.join(folder, "depiction.json")
        with open(page_path, "w", encoding="utf-8") as handle:
            json.dump(depiction_json(name, info, details, changelog, shot_url), handle, indent=2, ensure_ascii=False)
            handle.write("\n")
        title = html.escape(info.get("Name", name))
        shot_html = '<img src="screenshot.png" alt="Screenshot of the clock on the Apple TV screensaver" style="display:block;width:100%;height:auto;border-radius:14px">' if has_shot else ""
        icon_html = '<img class="app-icon" src="icon.png" alt="" width="88" height="88">' if os.path.exists(os.path.join(folder, "icon.png")) else ""
        page = f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<style>{PAGE_STYLE}</style>
</head>
<body>
<main>
<div class="card">
<div class="header">{icon_html}<div><h1>{title}</h1>
<p class="muted">Version {html.escape(info['Version'])} &middot; by {html.escape(info.get('Author', info.get('Maintainer', '')))}</p></div></div>
<p><a href="../../">Back to yuugo's Repo</a></p>
</div>
<div class="card shot">{shot_html}</div>
<div class="card">
<h2 style="margin-top:0">Details</h2>
{md_to_html(details)}
</div>
<div class="card">
<h2 style="margin-top:0">Changelog</h2>
{md_to_html(changelog)}
</div>
</main>
</body>
</html>
"""
        with open(os.path.join(folder, "index.html"), "w", encoding="utf-8") as handle:
            handle.write(page)
        written.append(name)
    return written


def scan(docs):
    if not os.path.isdir(docs):
        fail(f"no such docs directory: {docs}")
    stanzas = scan_debs(docs)
    package_files = write_packages(docs, stanzas)
    release = write_release(docs, stanzas, package_files)
    signing = sign_release(docs, release)
    write_index(docs, stanzas)
    depictions = write_depictions(docs, stanzas)
    print(f"packages: {len(stanzas)} stanza(s)")
    for name in sorted(package_files):
        print(f"  wrote {name} ({os.path.getsize(os.path.join(docs, name))} bytes)")
    print(f"  wrote Release, index.html")
    print(f"  release: {signing}")
    print(f"  depiction pages: {', '.join(depictions) or 'none'}")


def same_content(a, b):
    """Compare two debs by control and by the extracted tree (paths, modes, file hashes)."""
    def fingerprint(deb):
        control = run(["dpkg-deb", "-f", deb])
        with tempfile.TemporaryDirectory() as tmp:
            run(["dpkg-deb", "-x", deb, tmp])
            entries = []
            for root, dirs, files in os.walk(tmp):
                for name in sorted(dirs + files):
                    full = os.path.join(root, name)
                    rel = os.path.relpath(full, tmp)
                    st = os.lstat(full)
                    mode = oct(st.st_mode & 0o7777)
                    if os.path.islink(full):
                        entries.append((rel, "link", os.readlink(full), ""))
                    elif os.path.isdir(full):
                        entries.append((rel, "dir", mode, ""))
                    else:
                        with open(full, "rb") as handle:
                            digest = hashlib.sha256(handle.read()).hexdigest()
                        entries.append((rel, "file", mode, digest))
            return control, sorted(entries)
    return fingerprint(a) == fingerprint(b)


def add_deb(deb, docs):
    if not os.path.isfile(deb):
        fail(f"no such deb: {deb}")
    control = run(["dpkg-deb", "-f", deb])
    package = re.search(r"^Package: (.*)$", control, re.M).group(1).strip()
    if package.startswith(FORBIDDEN_PREFIX):
        fail(f"refusing to publish {package}: {FORBIDDEN_PREFIX} ids are samples", 2)
    debs_dir = os.path.join(docs, "debs")
    os.makedirs(debs_dir, exist_ok=True)
    target = os.path.join(debs_dir, os.path.basename(deb))
    if os.path.exists(target):
        if same_content(deb, target):
            print(f"already published, same contents: {target}")
            return
        fail(f"{os.path.basename(deb)} is already published with different contents. Bump the version in control.", 3)
    shutil.copy2(deb, target)
    print(f"copied {os.path.basename(deb)} to {debs_dir}")


def main(argv):
    if len(argv) < 2:
        fail("usage: repo_index.py scan [docs] | add-deb <deb> [docs] | same-content <a> <b>", 2)
    cmd = argv[1]
    if cmd == "scan":
        scan(os.path.abspath(argv[2]) if len(argv) > 2 else os.path.join(os.path.dirname(__file__), "..", "docs"))
    elif cmd == "add-deb":
        if len(argv) < 3:
            fail("add-deb needs a .deb path", 2)
        docs = os.path.abspath(argv[3]) if len(argv) > 3 else os.path.join(os.path.dirname(__file__), "..", "docs")
        add_deb(os.path.abspath(argv[2]), docs)
    elif cmd == "same-content":
        sys.exit(0 if same_content(argv[2], argv[3]) else 1)
    else:
        fail(f"unknown command {cmd}", 2)


if __name__ == "__main__":
    main(sys.argv)
