"""Renders tabset.qmd, pseudocode.qmd and no-code.qmd and checks which inline code links."""

import os
import re
import shutil
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
DOC_LINK = re.compile(r'<a [^>]*class="(racket-doc-link[^"]*)[^>]*>(.*?)</a>', re.S)
TAG = re.compile(r"<[^>]+>")


def doc_links(html: str) -> list:
    return [("python" if "python" in classes else "racket", TAG.sub("", text))
            for classes, text in DOC_LINK.findall(html)]


@pytest.fixture(scope="module")
def render(tmp_path_factory):
    if shutil.which("quarto") is None:
        if os.environ.get("REQUIRE_QUARTO"):
            pytest.fail("REQUIRE_QUARTO is set and quarto is not on PATH")
        pytest.skip("quarto is not on PATH")
    project = tmp_path_factory.mktemp("project")
    shutil.copytree(ROOT / "_extensions", project / "_extensions")

    def run(name: str) -> str:
        shutil.copy(ROOT / f"{name}.qmd", project)
        subprocess.run(["quarto", "render", f"{name}.qmd", "--to", "html"],
                       cwd=project, check=True)
        return (project / f"{name}.html").read_text(encoding="utf-8")

    return run


def test_a_tab_is_read_as_its_language_and_its_title_has_no_link(render):
    page = render("tabset")
    assert doc_links(page) == [
        ("python", "len"), ("python", "sorted(xs)"), ("racket", "foldl")]
    title = re.search(r"With <code>map</code>", page)
    assert title, "the tab's title lost its code, or links it"


def test_a_page_of_pseudocode_links_only_racket_forms_and_marked_code(render):
    assert doc_links(render("pseudocode")) == [
        ("racket", "(cons x lst)"), ("racket", "map"), ("python", "len")]


def test_the_hidden_page_source_is_not_a_code_block(render):
    page = render("no-code")
    assert "quarto-embedded-source-code" in page, "Quarto added no page source"
    assert doc_links(page) == [("racket", "lambda"), ("python", "sorted")]
