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

  // Mark the characters of a block's text that sit inside a string, a
  // character literal or a comment (; ..., nested #| |#, and #; datum), so
  // that a name there is not linked even when the page has no syntax
  // highlighting to mark them. The filter's reader makes the same split.
  function literalMask(text) {
    var n = text.length;
    var mask = new Uint8Array(n);
    var DELIM = /[\s()\[\]{}",'`;|]/;

    // The end of the comment, string or character literal at i, or -1.
    function literalEnd(i) {
      var c = text[i];
      var d = text[i + 1];
      var j;
      if (c === ";") {
        j = text.indexOf("\n", i);
        return j < 0 ? n : j;
      }
      if (c === "\"") {
        j = i + 1;
        while (j < n && text[j] !== "\"") j += text[j] === "\\" ? 2 : 1;
        return Math.min(j + 1, n);
      }
      if (c === "#" && d === "|") {
        var depth = 1;
        j = i + 2;
        while (j < n && depth > 0) {
          if (text[j] === "|" && text[j + 1] === "#") { depth--; j += 2; }
          else if (text[j] === "#" && text[j + 1] === "|") { depth++; j += 2; }
          else j++;
        }
        return j;
      }
      if (c === "#" && d === "\\") {
        j = i + 3;
        // #\space, #\u0041: a name only when the first character is a letter.
        if (/[A-Za-z]/.test(text[i + 2] || "")) {
          while (j < n && /[A-Za-z0-9]/.test(text[j])) j++;
        }
        return j;
      }
      if (c === "#" && d === ";") return datumEnd(i + 2);
      return -1;
    }

    // The end of the next datum from i, skipping space and comments first.
    function datumEnd(i) {
      for (;;) {
        while (i < n && /\s/.test(text[i])) i++;
        if (i >= n) return n;
        var isComment = text[i] === ";" ||
          (text[i] === "#" && (text[i + 1] === "|" || text[i + 1] === ";"));
        if (!isComment) break;
        i = literalEnd(i);
      }
      // Prefixes (' ` , ,@ #' #` #, #,@) and any space or comment between a
      // prefix and its datum.
      while (i < n) {
        var c = text[i];
        var d = text[i + 1];
        if (c === "'" || c === "`") {
          i++;
        } else if (c === ",") {
          i += d === "@" ? 2 : 1;
        } else if (c === "#" && (d === "'" || d === "`" || d === "&")) {
          i += 2;
        } else if (c === "#" && d === ",") {
          i += text[i + 2] === "@" ? 3 : 2;
        } else if (/\s/.test(c)) {
          i++;
        } else if (c === ";" || (c === "#" && (d === "|" || d === ";"))) {
          i = literalEnd(i);
        } else {
          break;
        }
      }
      var end = literalEnd(i);
      if (end >= 0) return end;
      if (text[i] === "#") {
        // #(...), #hash(...), #s(...): skip the tag to its bracket.
        var t = i + 1;
        while (t < n && !DELIM.test(text[t])) t++;
        if ("([{".indexOf(text[t]) >= 0) i = t;
      }
      if ("([{".indexOf(text[i]) >= 0) {
        var depth = 0;
        while (i < n) {
          var e = literalEnd(i);
          if (e >= 0) { i = e; continue; }
          if ("([{".indexOf(text[i]) >= 0) depth++;
          else if (")]}".indexOf(text[i]) >= 0 && --depth === 0) return i + 1;
          i++;
        }
        return n;
      }
      var j = i;
      while (j < n && !DELIM.test(text[j])) j++;
      return j === i ? i + 1 : j;
    }

    var i = 0;
    while (i < n) {
      var end = literalEnd(i);
      if (end < 0) { i++; continue; }
      for (var k = i; k < end && k < n; k++) mask[k] = 1;
      i = end;
    }
    return mask;
  }

  function linkText(node, links, mask, offset) {
    var text = node.nodeValue;
    var parts = [];
    var last = 0;
    var match;
    IDENT.lastIndex = 0;
    while ((match = IDENT.exec(text)) !== null) {
      var url = Object.prototype.hasOwnProperty.call(links, match[0]) ?
        links[match[0]] : null;
      if (!url || mask[offset + match.index]) continue;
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
    var blocks = document.querySelectorAll("pre code.racket, pre.racket > code");
    Array.prototype.forEach.call(blocks, function (code) {
      var mask = literalMask(code.textContent);
      var walker = document.createTreeWalker(code, NodeFilter.SHOW_TEXT);
      var nodes = [];
      var offset = 0;
      while (walker.nextNode()) {
        var node = walker.currentNode;
        if (!skipped(node, code)) nodes.push({ node: node, offset: offset });
        offset += node.nodeValue.length;
      }
      nodes.forEach(function (x) { linkText(x.node, links, mask, x.offset); });
    });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", run);
  } else {
    run();
  }
})();
