"""Tests for tools/build-python-map.py, on an inventory written here."""

import importlib.util
import zlib
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parents[1] / "build-python-map.py"
spec = importlib.util.spec_from_file_location("build_python_map", SCRIPT)
bpm = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bpm)

BODY = "\n".join([
    "len py:function 1 library/functions.html#$ -",
    "str.join py:method 1 library/stdtypes.html#$ -",
    "math py:module 0 library/math.html#module-$ -",
    "math.sqrt py:function 1 library/math.html#$ -",
    "PyList_New c:function 1 c-api/list.html#c.$ -",
    "for statement std:label -1 reference/compound_stmts.html#for -",
])


def inventory(body: str = BODY) -> bytes:
    return (b"# Sphinx inventory version 2\n# Project: Python\n# Version: 3.14\n"
            b"# The remainder of this file is compressed using zlib.\n"
            + zlib.compress(body.encode()))


def test_keeps_python_objects_only():
    table = bpm.build(bpm.read_inventory(inventory()), "https://x/")
    assert table["names"] == {
        "len": "library/functions.html#$",
        "math": "library/math.html#module-$",
        "math.sqrt": "library/math.html#$",
        "str.join": "library/stdtypes.html#$",
    }
    assert table["modules"] == ["math"]
    assert table["base"] == "https://x/"


def test_names_are_sorted_for_a_stable_table():
    table = bpm.build(bpm.read_inventory(inventory()), "https://x/")
    assert list(table["names"]) == sorted(table["names"])


def test_rejects_other_formats():
    with pytest.raises(SystemExit):
        bpm.read_inventory(b"# Sphinx inventory version 1\n")


def test_rejects_an_inventory_with_no_python_objects():
    only_c = "PyList_New c:function 1 c-api/list.html#c.$ -"
    with pytest.raises(SystemExit):
        bpm.build(bpm.read_inventory(inventory(only_c)), "https://x/")
