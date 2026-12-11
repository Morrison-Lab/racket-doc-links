// racket-doc-links: link the names in highlighted code blocks to their
// documentation.
//
// The Lua filter writes the links this page needs into a JSON script tag
// ({language: {name: URL}}), leaving out names the page binds itself. Each
// language's script (racket-doc-links-racket.js, racket-doc-links-python.js)
// finds the names in a block's text; this script applies the links, keeping
// the highlighter's spans. Quarto's code-link does the same for R chunks.
(function () {
  "use strict";

  // Highlighter spans whose text is not a name.
  var SKIP = /\b(?:co|st|ch|dv|bn|fl|in|al|wa|cv|do)\b/;

  function skipped(node, root) {
    for (var el = node.parentNode; el && el !== root; el = el.parentNode) {
      if (el.tagName === "A") return true;
      if (el.tagName === "SPAN" && SKIP.test(el.className)) return true;
    }
    return false;
  }

  // Replace the given [start, end) ranges of a text node with links.
  function linkRanges(node, ranges, lang) {
    var text = node.nodeValue;
    var parent = node.parentNode;
    var last = 0;
    ranges.forEach(function (r) {
      if (r.start > last) {
        parent.insertBefore(document.createTextNode(text.slice(last, r.start)), node);
      }
      var a = document.createElement("a");
      a.href = r.url;
      a.className = "racket-doc-link " + lang + "-doc-link";
      a.title = r.name + " in the " + r.label + " documentation";
      a.textContent = text.slice(r.start, r.end);
      parent.insertBefore(a, node);
      last = r.end;
    });
    if (last < text.length) {
      parent.insertBefore(document.createTextNode(text.slice(last)), node);
    }
    parent.removeChild(node);
  }

  function linkBlock(code, links, lang, module) {
    // Names come from the whole block's text, since the highlighter may
    // split one token over several nodes.
    var text = code.textContent;
    var walker = document.createTreeWalker(code, NodeFilter.SHOW_TEXT);
    var nodes = [];
    var offset = 0;
    while (walker.nextNode()) {
      var node = walker.currentNode;
      nodes.push({ node: node, start: offset, ranges: [],
                   skip: skipped(node, code) });
      offset += node.nodeValue.length;
    }
    var k = 0;
    module.ranges(text, links).forEach(function (r) {
      while (k < nodes.length &&
             nodes[k].start + nodes[k].node.nodeValue.length <= r.start) k++;
      var x = nodes[k];
      // Link a name only when one text node holds all of it.
      if (!x || x.skip || r.end > x.start + x.node.nodeValue.length) return;
      x.ranges.push({ start: r.start - x.start, end: r.end - x.start,
                      name: r.name, url: r.url, label: module.label });
    });
    nodes.forEach(function (x) {
      if (x.ranges.length) linkRanges(x.node, x.ranges, lang);
    });
  }

  function run() {
    var data = document.getElementById("racket-doc-links-map");
    if (!data) return;
    var map = JSON.parse(data.textContent);
    var modules = window.racketDocLinks || {};
    Object.keys(map).forEach(function (lang) {
      var module = modules[lang];
      if (!module) return;
      var blocks = document.querySelectorAll(module.selector);
      Array.prototype.forEach.call(blocks, function (code) {
        linkBlock(code, map[lang], lang, module);
      });
    });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", run);
  } else {
    run();
  }
})();
