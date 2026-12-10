// racket-doc-links: link each Racket identifier in a highlighted racket code
// block to its definition in the Racket documentation.
//
// The Lua filter writes the links this page needs into a JSON script tag
// (identifier -> URL), leaving out names the page binds itself, so this script
// only applies them. Quarto's code-link does the same for R chunks, but only R.
(function () {
  "use strict";

  // Characters that end a Racket identifier.
  var IDENT = /[^\s()\[\]{}",'`;|]+/g;
  // Highlighter spans whose text is not an identifier.
  var SKIP = /\b(?:co|st|ch|dv|bn|fl|in|al|wa|cv|do)\b/;

  function skipped(node, root) {
    for (var el = node.parentNode; el && el !== root; el = el.parentNode) {
      if (el.tagName === "A") return true;
      if (el.tagName === "SPAN" && SKIP.test(el.className)) return true;
    }
    return false;
  }

  function linkText(node, links) {
    var text = node.nodeValue;
    var parts = [];
    var last = 0;
    var match;
    IDENT.lastIndex = 0;
    while ((match = IDENT.exec(text)) !== null) {
      var url = Object.prototype.hasOwnProperty.call(links, match[0]) ?
        links[match[0]] : null;
      if (!url) continue;
      if (match.index > last) {
        parts.push(document.createTextNode(text.slice(last, match.index)));
      }
      var a = document.createElement("a");
      a.href = url;
      a.className = "racket-doc-link";
      a.title = match[0] + " in the Racket documentation";
      a.textContent = match[0];
      parts.push(a);
      last = match.index + match[0].length;
    }
    if (!parts.length) return;
    if (last < text.length) parts.push(document.createTextNode(text.slice(last)));
    var parent = node.parentNode;
    parts.forEach(function (p) { parent.insertBefore(p, node); });
    parent.removeChild(node);
  }

  function run() {
    var data = document.getElementById("racket-doc-links-map");
    if (!data) return;
    var links = JSON.parse(data.textContent);
    var blocks = document.querySelectorAll("pre code.racket, pre code.sourceCode.racket");
    Array.prototype.forEach.call(blocks, function (code) {
      var walker = document.createTreeWalker(code, NodeFilter.SHOW_TEXT);
      var nodes = [];
      while (walker.nextNode()) {
        if (!skipped(walker.currentNode, code)) nodes.push(walker.currentNode);
      }
      nodes.forEach(function (n) { linkText(n, links); });
    });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", run);
  } else {
    run();
  }
})();
