"""Upload a built Milk Money zip to CurseForge as a new file of the project.

    python tools/upload.py --dry-run                 check the zip and show what would be sent; nothing leaves
    python tools/upload.py --project 123456          the same, then ask CurseForge, then upload once confirmed
    python tools/upload.py --project 123456 --list-versions

It uploads dist/MilkMoney-<version>.zip as it is; it builds nothing. The version is the one in MilkMoney.toc
unless --version says another. The changelog sent is that version's section of the CHANGELOG.md in the zip.

Each upload is written down in tools/uploads.md, newest first, with its changelog. A version no newer than the
last one written there is not uploaded unless --allow-older is given.

The project ID is on the project's page ("Project ID"). It can also be set as CF_PROJECT_ID.

The upload token comes from https://authors.curseforge.com/#/settings/api-tokens and is read only from the
CF_API_KEY environment variable. It is never printed or saved. Keep it out of this repository.

API: https://support.curseforge.com/support/solutions/articles/9000197321-curseforge-api
"""

import argparse
import datetime
import json
import os
import re
import sys
import urllib.error
import urllib.request
import uuid
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ADDON = "MilkMoney"
LOG = ROOT / "tools" / "uploads.md"
BASE = "https://wow.curseforge.com"
AGENT = "addon-upload-script"


class Stop(Exception):
    """A reason not to go on, in words for the person running this."""


def toc_value(toc, key):
    found = re.search(r"^## %s:\s*(.+?)\s*$" % re.escape(key), toc, re.M)
    return found.group(1) if found else None


def game_version_name(interface):
    """16001 -> "1.60.1", 11507 -> "1.15.7": the interface number is the game's version, two digits a part."""
    if not re.fullmatch(r"\d{5,6}", interface or ""):
        raise Stop("MilkMoney.toc has no usable Interface number: %r" % interface)
    number = int(interface)
    return "%d.%d.%d" % (number // 10000, number // 100 % 100, number % 100)


def section(changelog, version):
    """The lines under "## <version>", up to the next heading of that level."""
    found = re.search(r"^## %s[ \t]*\n(.*?)(?=^## |\Z)" % re.escape(version), changelog, re.M | re.S)
    text = found.group(1).strip() if found else ""
    if not text:
        raise Stop("The zip's CHANGELOG.md says nothing under '## %s'." % version)
    return text


def numbers(version):
    return tuple(int(part) for part in version.split("."))


def last_uploaded():
    """The newest version written down as uploaded, or None."""
    text = LOG.read_text(encoding="utf-8") if LOG.is_file() else ""
    found = re.findall(r"^## (\d+\.\d+\.\d+)[ \t]*$", text, re.M)
    return max(found, key=numbers) if found else None


def write_down(version, release_type, file_id, changelog, day):
    text = LOG.read_text(encoding="utf-8") if LOG.is_file() else "# Uploads to CurseForge\n"
    entry = "## %s\n\n- Uploaded: %s, %s, file ID %s\n\n### Changelog\n\n%s\n" % (
        version, day, release_type, file_id, changelog)
    first = re.search(r"^## ", text, re.M)
    if first:
        text = text[:first.start()] + entry + "\n" + text[first.start():]
    else:
        text = text.rstrip("\n") + "\n\n" + entry
    LOG.write_text(text, encoding="utf-8")


def read_zip(path, version):
    """Checks that the zip is this addon at this version and holds nothing else. Returns what is needed of it."""
    if not path.is_file():
        raise Stop("No zip at %s. Build it first." % path)
    try:
        with zipfile.ZipFile(path) as z:
            if z.testzip() is not None:
                raise Stop("The zip is damaged: %s" % path)
            names = z.namelist()
            files = {name: z.read(name) for name in names}
    except zipfile.BadZipFile:
        raise Stop("Not a zip file: %s" % path)
    if len(names) != len(set(names)):
        raise Stop("The zip lists a file twice.")
    toc_name = "%s/%s.toc" % (ADDON, ADDON)
    if toc_name not in files:
        raise Stop("The zip has no %s." % toc_name)
    toc = files[toc_name].decode("utf-8")
    if toc_value(toc, "Version") != version:
        raise Stop("The zip's .toc says version %s, not %s." % (toc_value(toc, "Version"), version))
    listed = [line.strip() for line in toc.splitlines() if line.strip().endswith(".lua") and not line.startswith("#")]
    wanted = {"%s/%s" % (ADDON, f) for f in listed + [ADDON + ".toc", "LICENSE", "CHANGELOG.md"]}
    missing, extra = sorted(wanted - set(files)), sorted(set(files) - wanted)
    if missing:
        raise Stop("The zip lacks: %s" % ", ".join(missing))
    if extra:  # anything else, such as a private plugin, must not be published
        raise Stop("The zip holds files that are not part of the addon: %s" % ", ".join(extra))
    return {
        "files": files,
        "interface": toc_value(toc, "Interface"),
        "changelog": section(files["%s/CHANGELOG.md" % ADDON].decode("utf-8").replace("\r\n", "\n"), version),
    }


def differing(files):
    """The zip's files that are not what the working copy has now."""
    out = []
    for name, data in files.items():
        here = ROOT / name.split("/", 1)[1]
        if not here.is_file() or here.read_bytes().replace(b"\r\n", b"\n") != data.replace(b"\r\n", b"\n"):
            out.append(name.split("/", 1)[1])
    return sorted(out)


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None  # the token goes to the address above and nowhere it points on to


def call(path, token, data=None, content_type=None):
    headers = {"X-Api-Token": token, "User-Agent": AGENT, "Accept": "application/json"}
    if content_type:
        headers["Content-Type"] = content_type
    request = urllib.request.Request(BASE + path, data=data, headers=headers)
    try:
        with urllib.request.build_opener(NoRedirect).open(request, timeout=120) as answer:
            body = answer.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", "replace").replace(token, "<token>")
        raise Stop("CurseForge answered %s %s for %s\n%s" % (e.code, e.reason, path, body[:2000]))
    except urllib.error.URLError as e:
        raise Stop("Could not reach CurseForge: %s" % e.reason)
    try:
        return json.loads(body)
    except ValueError:
        raise Stop("CurseForge's answer to %s was not JSON:\n%s" % (path, body.replace(token, "<token>")[:2000]))


def multipart(metadata, file_name, file_data):
    boundary = "----upload" + uuid.uuid4().hex
    parts = [
        ('Content-Disposition: form-data; name="metadata"\r\nContent-Type: application/json; charset=utf-8',
         json.dumps(metadata).encode("utf-8")),
        ('Content-Disposition: form-data; name="file"; filename="%s"\r\nContent-Type: application/zip' % file_name,
         file_data),
    ]
    body = b""
    for head, data in parts:
        body += ("--%s\r\n%s\r\n\r\n" % (boundary, head)).encode("utf-8") + data + b"\r\n"
    body += ("--%s--\r\n" % boundary).encode("utf-8")
    return body, "multipart/form-data; boundary=" + boundary


def describe(versions, ids):
    names = {v["id"]: v["name"] for v in versions}
    return ", ".join("%s (id %s)" % (names.get(i, "unknown"), i) for i in ids)


def pick_versions(versions, wanted, chosen):
    """The game version ids to send: those chosen by hand, else the one entry named like the .toc's version."""
    if chosen:
        unknown = [i for i in chosen if i not in {v["id"] for v in versions}]
        if unknown:
            raise Stop("CurseForge has no game version with id %s." % ", ".join(map(str, unknown)))
        return chosen
    same = [v for v in versions if v["name"] == wanted]
    if len(same) == 1:
        return [same[0]["id"]]
    near = same or [v for v in versions if v["name"].startswith(wanted.rsplit(".", 1)[0] + ".")]
    lines = ["  --game-version-id %s   %s (type %s)" % (v["id"], v["name"], v.get("gameVersionTypeID"))
             for v in near]
    problem = "more than one game version" if same else "no game version"
    raise Stop("CurseForge has %s named %s, so choose with --game-version-id.\n%s" % (
        problem, wanted, "\n".join(lines) or "  Nothing close; see --list-versions."))


def run(argv, ask=input, env=os.environ):
    parser = argparse.ArgumentParser(description="Upload a built Milk Money zip to CurseForge.")
    parser.add_argument("--project", help="the CurseForge project ID (or set CF_PROJECT_ID)")
    parser.add_argument("--version", help="the version to upload (default: MilkMoney.toc's)")
    parser.add_argument("--release-type", choices=["release", "beta", "alpha"], default="release")
    parser.add_argument("--game-version-id", type=int, action="append", help="can be given more than once")
    parser.add_argument("--allow-older", action="store_true",
                        help="upload even though this version or a newer one is written down as uploaded")
    parser.add_argument("--dry-run", action="store_true", help="check and show; send nothing")
    parser.add_argument("--list-versions", action="store_true", help="show CurseForge's game versions")
    options = parser.parse_args(argv)

    token = env.get("CF_API_KEY", "").strip()
    if options.list_versions:
        if not token:
            raise Stop("Set CF_API_KEY to your CurseForge upload token first.")
        for v in call("/api/game/versions", token):
            print("%-8s %-12s type %s" % (v["id"], v["name"], v.get("gameVersionTypeID")))
        return 0

    version = options.version or toc_value((ROOT / (ADDON + ".toc")).read_text(encoding="utf-8"), "Version")
    if not re.fullmatch(r"\d+\.\d+\.\d+", version or ""):
        raise Stop("Not a version number: %r" % version)
    path = ROOT / "dist" / ("%s-%s.zip" % (ADDON, version))
    built = read_zip(path, version)
    wanted = game_version_name(built["interface"])
    data = path.read_bytes()

    print("Zip:          %s (%d files, %d bytes)" % (path.relative_to(ROOT), len(built["files"]), len(data)))
    last = last_uploaded()
    print("Last upload:  %s" % (last or "none written down"))
    print("Release type: %s" % options.release_type)
    print("Game version: %s (from Interface %s)" % (wanted, built["interface"]))
    print("Changelog:\n%s" % "\n".join("    " + line for line in built["changelog"].splitlines()))
    changed = differing(built["files"])
    if changed:
        print("\nNote: the working copy has changed since this zip was built. Those changes are NOT in it:\n    %s"
              % ", ".join(changed))
    repeat = last is not None and numbers(version) <= numbers(last)
    if repeat:
        print("\nNote: %s is not newer than %s, the last version written down as uploaded." % (version, last))
    if options.dry_run:
        print("\nDry run: nothing was sent.")
        return 0
    if repeat and not options.allow_older:
        raise Stop("Not uploading %s: %s is written down as uploaded. --allow-older does it anyway." % (version, last))

    project = options.project or env.get("CF_PROJECT_ID", "")
    if not re.fullmatch(r"\d+", project):
        raise Stop("Give the project ID with --project (digits, from the project's page) or CF_PROJECT_ID.")
    if not token:
        raise Stop("Set CF_API_KEY to your CurseForge upload token first.")
    versions = call("/api/game/versions", token)
    ids = pick_versions(versions, wanted, options.game_version_id)

    print("\nProject ID:   %s" % project)
    print("Sent as:      %s" % describe(versions, ids))
    print("This publishes the file on CurseForge.")
    try:
        answer = ask("Type %s to upload, anything else to stop: " % version)
    except (EOFError, KeyboardInterrupt):
        answer = ""
    if answer.strip() != version:
        print("Not uploaded.")
        return 1

    metadata = {
        "changelog": built["changelog"],
        "changelogType": "markdown",
        "displayName": path.name,
        "gameVersions": ids,
        "releaseType": options.release_type,
    }
    body, content_type = multipart(metadata, path.name, data)
    result = call("/api/projects/%s/upload-file" % project, token, body, content_type)
    if not isinstance(result, dict) or "id" not in result:
        raise Stop("CurseForge did not give a file ID. Check the project's files page before trying again.\n%s"
                   % json.dumps(result)[:2000])
    print("Uploaded as file %s. CurseForge reviews it before it is offered to players." % result["id"])
    day = datetime.date.today().isoformat()
    try:
        write_down(version, options.release_type, result["id"], built["changelog"], day)
        print("Written down in %s." % LOG.name)
    except OSError as e:  # the upload stands: say what has to be added by hand
        print("The upload worked, but %s could not be written: %s. Add by hand: %s, %s, %s, file ID %s."
              % (LOG.name, e, version, day, options.release_type, result["id"]))
    return 0


def main():
    try:
        return run(sys.argv[1:])
    except Stop as why:
        print("\nStopped: %s" % why, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
