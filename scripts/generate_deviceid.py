#!/usr/bin/env python3
"""Regenerates lib/src/deviceid_data.dart from the APRS device identification database
(https://github.com/aprsorg/aprs-deviceid, CC BY-SA 2.0, maintained by OH7LZB).

Usage: python3 scripts/generate_deviceid.py <path to a clone of aprsorg/aprs-deviceid>

Contact addresses are dropped; everything the library uses is kept as it is. Needs PyYAML.
"""

import pathlib
import subprocess
import sys

import yaml


def dart_string(s: str) -> str:
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$').replace('\n', '\\n').replace('\r', '\\r') + "'"


def device_expr(entry: dict) -> str:
    parts = []
    for key in ("vendor", "model", "class", "os"):
        if entry.get(key) is not None:
            field = "className" if key == "class" else key
            parts.append(f"{field}: {dart_string(str(entry[key]))}")
    if entry.get("features") is not None:
        features = ", ".join(dart_string(str(x)) for x in entry["features"])
        parts.append(f"features: [{features}]")
    return "DeviceEntry(" + ", ".join(parts) + ")"


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: python3 scripts/generate_deviceid.py <path to aprs-deviceid checkout>", file=sys.stderr)
        return 2
    src = pathlib.Path(sys.argv[1])
    doc = yaml.safe_load((src / "tocalls.yaml").read_text(encoding="utf-8"))
    commit = subprocess.run(
        ["git", "-C", str(src), "log", "-1", "--format=%H %cs"], capture_output=True, text=True, check=True
    ).stdout.strip()
    sha, date = commit.split(" ", 1)

    lines = [
        "// Generated from the APRS device identification database,",
        f"// https://github.com/aprsorg/aprs-deviceid (commit {sha[:8]}, {date}), maintained by",
        "// Hessu, OH7LZB, and licensed under CC BY-SA 2.0 (see THIRD-PARTY-NOTICES.md). Contact addresses",
        "// are left out; nothing else is changed. Do not edit by hand.",
        "",
        "import 'types.dart';",
        "",
        "class DeviceEntry {",
        "  final String? vendor;",
        "  final String? model;",
        "  final String? className;",
        "  final String? os;",
        "  final List<String>? features;",
        "  const DeviceEntry({this.vendor, this.model, this.className, this.os, this.features});",
        "  DeviceInfo toInfo() => DeviceInfo(",
        "        vendor: vendor,",
        "        model: model,",
        "        className: className,",
        "        os: os,",
        "        features: features == null ? null : List<String>.of(features!),",
        "      );",
        "}",
        "",
        "class DeviceClassInfo {",
        "  final String className;",
        "  final String shown;",
        "  final String description;",
        "  const DeviceClassInfo(this.className, this.shown, this.description);",
        "}",
        "",
        f"const String deviceidSourceRepository = {dart_string('https://github.com/aprsorg/aprs-deviceid')};",
        f"const String deviceidSourceCommit = {dart_string(sha)};",
        f"const String deviceidSourceDate = {dart_string(date)};",
        "",
        "class TocallEntry {",
        "  final String tocall;",
        "  final DeviceEntry device;",
        "  const TocallEntry(this.tocall, this.device);",
        "}",
        "",
        "class MicEEntry {",
        "  final String suffix;",
        "  final DeviceEntry device;",
        "  const MicEEntry(this.suffix, this.device);",
        "}",
        "",
        "class MicELegacyEntry {",
        "  final String prefix;",
        "  final String? suffix;",
        "  final DeviceEntry device;",
        "  const MicELegacyEntry(this.prefix, this.suffix, this.device);",
        "}",
        "",
        "/// Destination (tocall) patterns: `?` one character, `*` anything, `n` a digit.",
        "const List<TocallEntry> tocallEntries = [",
    ]
    for e in doc["tocalls"]:
        lines.append(f"  TocallEntry({dart_string(str(e['tocall']))}, {device_expr(e)}),")
    lines += [
        "];",
        "",
        "/// New-style Mic-E two-character suffixes (after a backtick or apostrophe type code).",
        "const List<MicEEntry> micEEntries = [",
    ]
    for e in doc["mice"]:
        lines.append(f"  MicEEntry({dart_string(str(e['suffix']))}, {device_expr(e)}),")
    lines += [
        "];",
        "",
        "/// Legacy (Kenwood) Mic-E prefix and suffix.",
        "const List<MicELegacyEntry> micELegacyEntries = [",
    ]
    for e in doc["micelegacy"]:
        suffix = dart_string(str(e["suffix"])) if e.get("suffix") is not None else "null"
        lines.append(f"  MicELegacyEntry({dart_string(str(e['prefix']))}, {suffix}, {device_expr(e)}),")
    lines += [
        "];",
        "",
        "/// Device classes.",
        "const List<DeviceClassInfo> deviceClasses = [",
    ]
    for e in doc["classes"]:
        lines.append(
            f"  DeviceClassInfo({dart_string(str(e['class']))}, {dart_string(str(e['shown']))}, {dart_string(str(e['description']))}),"
        )
    lines += ["];", ""]
    dest = pathlib.Path(__file__).resolve().parent.parent / "lib" / "src" / "deviceid_data.dart"
    dest.write_text("\n".join(lines), encoding="utf-8")
    try:
        subprocess.run(["dart", "format", str(dest)], check=True, capture_output=True, text=True)
    except FileNotFoundError:
        print("warning: dart not found; run dart format on the generated file", file=sys.stderr)
    except subprocess.CalledProcessError as e:
        print(f"dart format failed: {e.stderr}", file=sys.stderr)
        return 1
    print(f"wrote {dest} ({len(doc['tocalls'])} tocalls, {len(doc['mice'])} mice, {len(doc['micelegacy'])} legacy) from {sha[:8]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
