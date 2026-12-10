#lang racket/base
;; Print a JSON object mapping each identifier that the given modules export
;; to the URL of its definition in the Racket documentation.
;; Usage: racket build-map.rkt racket rackunit ...
(require racket/list racket/string racket/path
         setup/xref scribble/xref json net/url)

(define xref (load-collections-xref))
(define doc-root (find-system-path 'doc-dir))

(define (doc-url path anchor)
  ;; path is the installed HTML file, e.g. .../doc/reference/pairs.html
  (define parts (map path->string (explode-path path)))
  (define tail (take-right parts 2))
  (string-append "https://docs.racket-lang.org/" (string-join tail "/")
                 (if anchor (string-append "#" (uri-encode* anchor)) "")))

(define (uri-encode* s)
  ;; The docs' own hrefs percent-encode the anchor's punctuation.
  (apply string-append
         (for/list ([c (in-string s)])
           (if (or (char-alphabetic? c) (char-numeric? c)
                   (memv c '(#\. #\- #\_ #\~)))
               (string c)
               (let ([b (bytes->list (string->bytes/utf-8 (string c)))])
                 (apply string-append
                        (for/list ([x b])
                          (string-append "%" (string-upcase
                                              (if (< x 16)
                                                  (string-append "0" (number->string x 16))
                                                  (number->string x 16)))))))))))

(define table (make-hash))
;; Names that read as ordinary punctuation in prose and pseudo-code:
;; `...` stands for "and so on" far more often than for the syntax-pattern
;; ellipsis, and `_` for "anything".
(define skipped '(... _))

(for ([name (in-vector (current-command-line-arguments))])
  (define mod (string->symbol name))
  (dynamic-require mod #f)
  (define-values (vars stxs) (module->exports mod))
  (for* ([phase+ids (append vars stxs)]
         #:when (eqv? (car phase+ids) 0)
         [id (cdr phase+ids)])
    (define sym (car id))
    (unless (or (hash-ref table sym #f) (memq sym skipped))
      (define tag (xref-binding->definition-tag xref (list mod sym) 0))
      (when tag
        (define-values (path anchor) (xref-tag->path+anchor xref tag))
        (when path
          (hash-set! table sym (doc-url path anchor)))))))

;; One name per line, sorted, so a rebuild's diff shows only what changed.
(define names (sort (hash-keys table) symbol<?))
(printf "{\n")
(for ([k names] [i (in-naturals)])
  (printf "~a~a: ~a\n"
          (if (zero? i) " " ",")
          (jsexpr->string (symbol->string k))
          (jsexpr->string (hash-ref table k))))
(printf "}\n")
