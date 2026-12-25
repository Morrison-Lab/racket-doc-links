// racket-doc-links, Python: find the dotted names of a python code block that
// the page's link table names. racket-doc-links.js applies the links.
//
// The table's keys are dotted names as the page writes them (math,
// math.sqrt, np.mean), each one a prefix of a name the page uses. Each part
// of a dotted name links to the prefix that ends with it, so in math.sqrt,
// math links to the module and sqrt to the function.
(function () {
  "use strict";

  // A dotted name; a name after a dot is an attribute of something else.
  var DOTTED = /[A-Za-z_\u0080-\uffff][\w\u0080-\uffff]*(?:\s*\.\s*[A-Za-z_\u0080-\uffff][\w\u0080-\uffff]*)*/g;
  var PART = /[A-Za-z_\u0080-\uffff][\w\u0080-\uffff]*/g;

  // Mark the characters of the text that sit in a comment or a string,
  // f-strings included, as the filter's tokenizer does.
  function literalMask(text) {
    var n = text.length;
    var mask = new Uint8Array(n);
    var i = 0;
    while (i < n) {
      var c = text[i];
      var start = i;
      if (c === "#") {
        while (i < n && text[i] !== "\n") i++;
      } else if (c === "\"" || c === "'") {
        var triple = text.substr(i, 3) === c + c + c;
        i += triple ? 3 : 1;
        while (i < n) {
          if (text[i] === "\\") { i += 2; continue; }
          if (triple && text.substr(i, 3) === c + c + c) { i += 3; break; }
          if (!triple && text[i] === c) { i++; break; }
          if (!triple && text[i] === "\n") break;
          i++;
        }
      } else {
        i++;
        continue;
      }
      for (var k = start; k < i && k < n; k++) mask[k] = 1;
    }
    return mask;
  }

  function ranges(text, links) {
    var has = Object.prototype.hasOwnProperty;
    var mask = literalMask(text);
    var found = [];
    var match;
    DOTTED.lastIndex = 0;
    while ((match = DOTTED.exec(text)) !== null) {
      var start = match.index;
      if (mask[start]) continue;
      // A string prefix (r"...", f'...') is part of the string.
      if (mask[start + match[0].length]) continue;
      // Part of a number (1j), or an attribute of something else (x).y.
      if (/[\w\u0080-\uffff]/.test(text[start - 1] || "")) continue;
      var b = start - 1;
      while (b >= 0 && /\s/.test(text[b])) b--;
      if (text[b] === ".") continue;
      // A keyword argument's name (key=len) is not a use.
      if (/^\s*=(?!=)/.test(text.slice(start + match[0].length))) continue;
      var key = "";
      var part;
      PART.lastIndex = 0;
      while ((part = PART.exec(match[0])) !== null) {
        key = key ? key + "." + part[0] : part[0];
        if (!has.call(links, key)) continue;
        found.push({ start: start + part.index,
                     end: start + part.index + part[0].length,
                     name: key, url: links[key] });
      }
    }
    return found;
  }

  window.racketDocLinks = window.racketDocLinks || {};
  window.racketDocLinks.python = {
    label: "Python",
    selector: "pre code.python, pre.python > code",
    ranges: ranges,
  };
})();
