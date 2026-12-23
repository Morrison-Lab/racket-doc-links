"""Renders div-titles.qmd and checks that no div title links its code."""

import os
import re
import shutil
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
DOC_LINK = re.compile(r'<a [^>]*class="racket-doc-link[^>]*>.*?</a>', re.S)
TAG = re.compile(r"<[^>]+>")
NAMES = ["lambda", "map", "filter", "foldl", "cons", "append", "length",
         "reverse", "len(xs)", "vector"]
HEADING = "string"  # in div-titles.qmd's one heading that is no div's title


@pytest.fixture(scope="module")
def page(tmp_path_factory) -> str:
    if shutil.which("quarto") is None:
        if os.environ.get("REQUIRE_QUARTO"):
            pytest.fail("REQUIRE_QUARTO is set and quarto is not on PATH")
        pytest.skip("quarto is not on PATH")
    project = tmp_path_factory.mktemp("project")
    shutil.copytree(ROOT / "_extensions", project / "_extensions")
    shutil.copy(ROOT / "div-titles.qmd", project)
    subprocess.run(["quarto", "render", "div-titles.qmd", "--to", "html"],
                   cwd=project, check=True)
    return (project / "div-titles.html").read_text(encoding="utf-8")


def test_each_name_links_once_and_only_in_its_body(page):
    links = list(DOC_LINK.finditer(page))
    assert [TAG.sub("", m.group()) for m in links] == [*NAMES, HEADING]
    for m in links[:-1]:
        assert page[:m.start()].rstrip().endswith("The body links")


def test_titles_keep_their_code(page):
    text = TAG.sub("", page)
    assert "lambda in a heading title" in text
    assert "length in a callout title" in text


def test_a_link_written_in_a_title_stays(page):
    assert re.search(
        r'<a href="https://example\.com/"[^>]*><code>filter</code></a>', page)
