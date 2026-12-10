// racket-doc-links, Racket: find the identifiers of a racket code block that
// the page's link table names. racket-doc-links.js applies the links.
(function () {
  "use strict";

  // Characters that end a Racket identifier.
  var IDENT = /[^\s()\[\]{}",'`;|]+/g;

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
        } else if (c === "#" && /^c[si]/i.test(text.slice(i + 1, i + 3))) {
          i += 3;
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

  // The [start, end) ranges of the block's text to link, with their URLs.
  function ranges(text, links) {
    var has = Object.prototype.hasOwnProperty;
    var mask = literalMask(text);
    var found = [];
    var match;
    IDENT.lastIndex = 0;
    while ((match = IDENT.exec(text)) !== null) {
      var name = match[0];
      if (!has.call(links, name) || mask[match.index]) continue;
      found.push({ start: match.index, end: match.index + name.length,
                   name: name, url: links[name] });
    }
    return found;
  }

  window.racketDocLinks = window.racketDocLinks || {};
  window.racketDocLinks.racket = {
    label: "Racket",
    selector: "pre code.racket, pre.racket > code",
    ranges: ranges,
  };
})();
