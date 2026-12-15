#!/usr/bin/env python3
"""Canonicalize WirePlumber stream properties for Git."""

import json
import sys
from decimal import Decimal

HEADER = "[stream-properties]"


def serialize_json(value):
    """Serialize JSON with sorted keys and WirePlumber's numeric format."""
    if value is None:
        return "null"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, Decimal):
        return format(value, ".6f")
    if isinstance(value, int):
        return str(value)
    if isinstance(value, list):
        return "[" + ", ".join(serialize_json(item) for item in value) + "]"
    if isinstance(value, dict):
        pairs = (
            f"{json.dumps(key, ensure_ascii=False)}:{serialize_json(value[key])}"
            for key in sorted(value)
        )
        return "{" + ", ".join(pairs) + "}"
    raise TypeError(f"unsupported JSON value: {type(value).__name__}")


def normalize_stream_properties(content):
    """Sort stream records and their JSON properties."""
    lines = content.splitlines()
    if not lines or lines[0] != HEADER:
        raise ValueError(f"expected {HEADER} header")

    records = []
    for line_number, line in enumerate(lines[1:], start=2):
        if not line:
            continue
        stream, separator, serialized = line.partition("=")
        if not separator:
            raise ValueError(f"line {line_number} has no stream properties")
        properties = json.loads(serialized, parse_float=Decimal)
        records.append((stream, serialize_json(properties)))

    records.sort(key=lambda record: record[0])
    return "\n".join([HEADER, *(f"{stream}={properties}" for stream, properties in records)]) + "\n"


def main():
    try:
        sys.stdout.write(normalize_stream_properties(sys.stdin.read()))
    except ValueError as error:
        print(f"Cannot normalize WirePlumber stream properties: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
