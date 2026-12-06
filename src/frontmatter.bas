' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' frontmatter -- the YAML subset at the top of settings and contract files.
'
' gBASIC has no YAML reader, so this reads exactly the subset those files
' use and refuses anything else by line number rather than guessing:
'
'     key: value                a scalar; "double" or 'single' quotes optional
'     key: [a, b, "c d"]        a list, on one line ([] is empty)
'     key:                      followed by indented `- item` lines: a list
'     key:                      followed by indented `child: value` lines: a
'                               record, whose children are scalars, one-line
'                               lists, or a `- item` list indented under them
'     # a comment               anywhere, and after a value: `key: v  # note`
'
' Values stay TEXT. A caller converts at its boundary (number(), or
' `x = "true"`), because a reader that guessed types would make `1` and `true`
' compare equal (gBASIC's `1 = true` is true) and lose `007`.
'
' A document is kept as its lines, so `render(parse(text))` is `text`
' byte for byte, and `set` rewrites one value inside its line, keeping the
' key's spelling, the spacing and the comment.

library frontmatter

    ' Parse a whole file. Returns
    '   { ok, error, line, has_front, head, lines, close, body }
    ' `lines` are the lines between the two `---`, each
    '   { kind, raw, indent, key, value, value_at, value_len }
    ' with kind one of "blank", "comment", "field", "item", "child".
    ' A file with no front matter is ok, with has_front false and all of it
    ' the body.
    function parse(text)
        doc = { ok: true, error: "", line: 0, has_front: false, head: "",
                lines: [], close: "", body: text }
        if not starts_with(text, "---" + chr(10)) then
            return doc
        end if
        rest = mid(text, 4, len(text))
        rows = []
        lineno = 1
        closed = false
        while rest != ""
            nl = find(rest, chr(10))
            if nl = nothing then
                raw = rest
                ending = ""
                rest = ""
            else
                raw = mid(rest, 0, nl)
                ending = chr(10)
                rest = mid(rest, nl + 1, len(rest))
            end if
            lineno = lineno + 1
            if trim(raw) = "---" and _indent(raw) = 0 then
                doc.close = raw + ending
                doc.body = rest
                closed = true
                break
            end if
            row = _classify(raw)
            if not row.ok then
                return _refuse(doc, lineno, row.error)
            end if
            rows = append(rows, row.line)
        end while
        if not closed then
            return _refuse(doc, 1, "the front matter opened here is never closed by a line holding only ---")
        end if
        checked = _check_shape(rows)
        if not checked.ok then
            return _refuse(doc, checked.line, checked.error)
        end if
        doc.has_front = true
        doc.head = "---" + chr(10)
        doc.lines = rows
        return doc
    end function

    ' The document's text, exactly as it was read, with any `set` applied.
    function render(doc)
        if not doc.has_front then
            return doc.body
        end if
        parts = [doc.head]
        for each row in doc.lines
            parts = append(parts, row.raw + chr(10))
        end for
        parts = append(parts, doc.close)
        parts = append(parts, doc.body)
        return join(parts, "")
    end function

    ' The front matter as a record of text values: a scalar is a string, a
    ' list an array of strings, a nested block a record of either.
    function fields(doc)
        out = {}
        i = 0
        while i < count(doc.lines)
            row = doc.lines[i]
            if row.kind = "field" then
                if row.value != "" then
                    out[row.key] = _value(row.value)
                    i = i + 1
                else
                    block = _block(doc.lines, i + 1)
                    out[row.key] = block.value
                    i = block.next
                end if
            else
                i = i + 1
            end if
        end while
        return out
    end function

    ' One top-level field's value, or `fallback` when it is absent.
    function get(doc, key, fallback)
        return default(fields(doc)[key], fallback)
    end function

    ' Set a top-level scalar or one-line list, keeping the line's key, spacing
    ' and comment. A key not present is added at the end of the front matter;
    ' a document with no front matter gains one. Refuses (ok false) a key that
    ' holds an indented block, since rewriting that is not a one-line change.
    function set(doc, key, value)
        text = _format(value)
        if not doc.has_front then
            doc.has_front = true
            doc.head = "---" + chr(10)
            doc.close = "---" + chr(10)
        end if
        for each row, i in doc.lines
            if row.kind = "field" and row.key = key then
                if row.value = "" and i + 1 < count(doc.lines) and doc.lines[i + 1].indent > 0 then
                    return _refuse(doc, 0, "'" + key + "' holds an indented block, which set does not rewrite")
                end if
                doc.lines[i] = _rewrite(row, text)
                return doc
            end if
        end for
        raw = key + ": " + text
        doc.lines = append(doc.lines, _line("field", raw, 0, key, text, len(key) + 2, len(text)))
        return doc
    end function

    ' ------------------------------------------------------------ internals

    ' A field line with its value replaced by `text`. The key, the space after
    ' the colon and a trailing comment are kept, and the comment keeps its
    ' column while there is room for it to.
    function _rewrite(row, text)
        before = mid(row.raw, 0, row.value_at)
        after = mid(row.raw, row.value_at + row.value_len, len(row.raw))
        if row.value_len = 0 then
            ' `key:` alone, or `key:   # comment`: the value goes one space
            ' after the colon and the comment, if any, follows it.
            colon_end = row.indent + len(row.key) + 1
            gap = row.value_at - colon_end
            prefix = mid(row.raw, 0, colon_end)
            if after = "" then
                raw = prefix + " " + text
                return _line("field", raw, row.indent, row.key, text, colon_end + 1, len(text))
            end if
            pad = repeat(" ", max([1, gap - 1 - len(text)]))
            raw = prefix + " " + text + pad + after
            return _line("field", raw, row.indent, row.key, text, colon_end + 1, len(text))
        end if
        lead = len(after) - len(trim(after))
        if trim(after) != "" and lead > 0 then
            ' `key: old   # comment`: grow or shrink the padding.
            pad = repeat(" ", max([1, lead - (len(text) - row.value_len)]))
            after = pad + trim(after)
        end if
        raw = before + text + after
        return _line("field", raw, row.indent, row.key, text, len(before), len(text))
    end function

    function _line(kind, raw, indent, key, value, value_at, value_len)
        return { kind: kind, raw: raw, indent: indent, key: key, value: value,
                 value_at: value_at, value_len: value_len }
    end function

    function _refuse(doc, line, message)
        doc.ok = false
        doc.line = line
        doc.error = message
        return doc
    end function

    function _indent(raw)
        n = 0
        while n < len(raw) and mid(raw, n, 1) = " "
            n = n + 1
        end while
        return n
    end function

    ' One raw line into { ok, error, line }.
    function _classify(raw)
        if _indent(raw) < len(raw) and mid(raw, _indent(raw), 1) = chr(9) then
            return { ok: false, error: "indent with spaces, not a tab", line: unknown }
        end if
        if ends_with(raw, chr(13)) then
            return { ok: false, error: "the line ends in a carriage return; save the file with Unix line endings", line: unknown }
        end if
        indent = _indent(raw)
        body = mid(raw, indent, len(raw))
        if trim(body) = "" then
            return { ok: true, error: "", line: _line("blank", raw, indent, "", "", 0, 0) }
        end if
        if starts_with(body, "#") then
            return { ok: true, error: "", line: _line("comment", raw, indent, "", "", 0, 0) }
        end if
        if starts_with(body, "- ") or body = "-" then
            at = indent + 2 if body != "-" else indent + 1
            v = _split_value(mid(raw, at, len(raw)))
            if not v.ok then
                return { ok: false, error: v.error, line: unknown }
            end if
            return { ok: true, error: "", line: _line("item", raw, indent, "", v.value, at + v.at, v.length) }
        end if
        colon = find(body, ":")
        if colon = nothing then
            return { ok: false, error: "expected `key: value`, a `- item`, or a # comment", line: unknown }
        end if
        key = mid(body, 0, colon)
        if trim(key) != key or key = "" or not _is_key(key) then
            return { ok: false, error: "'" + key + "' is not a key this reader takes: letters, digits, _ and -", line: unknown }
        end if
        after_colon = mid(body, colon + 1, len(body))
        if after_colon != "" and not starts_with(after_colon, " ") then
            return { ok: false, error: "put a space after the colon in '" + key + ":'", line: unknown }
        end if
        start = indent + colon + 1
        v = _split_value(mid(raw, start, len(raw)))
        if not v.ok then
            return { ok: false, error: v.error, line: unknown }
        end if
        kind = "field" if indent = 0 else "child"
        return { ok: true, error: "", line: _line(kind, raw, indent, key, v.value, start + v.at, v.length) }
    end function

    function _is_key(key)
        return not is_unknown(match(key, "^[A-Za-z0-9_-]+$"))
    end function

    ' The text after a colon or a dash: where the value starts, how long it
    ' is, and what it is, with a trailing ` # comment` left out. Refuses the
    ' YAML this reader does not take.
    function _split_value(s)
        i = 0
        while i < len(s) and mid(s, i, 1) = " "
            i = i + 1
        end while
        if i = len(s) or mid(s, i, 1) = "#" then
            return { ok: true, error: "", at: i, length: 0, value: "" }
        end if
        first = mid(s, i, 1)
        if first = "|" or first = ">" then
            return { ok: false, error: "multi-line strings (| and >) are not taken; put long text in the file's body" }
        end if
        if first = "&" or first = "*" or first = "!" or first = "{" then
            return { ok: false, error: "'" + first + "' (anchors, aliases, tags, inline records) is not taken" }
        end if
        j = i
        quote = ""
        depth = 0
        stop_at = len(s)
        ' A quote opens a quoted value only where a value starts: at the
        ' start, or after `[` or `,` in a list. Elsewhere it is an apostrophe.
        at_start = true
        while j < len(s)
            c = mid(s, j, 1)
            if quote != "" then
                if c = chr(92) and quote = chr(34) then
                    j = j + 1
                else if c = quote then
                    quote = ""
                end if
            else if (c = chr(34) or c = "'") and at_start then
                quote = c
            else if c = "[" and at_start then
                depth = depth + 1
            else if c = "]" and depth > 0 then
                depth = depth - 1
            else if c = "#" and mid(s, j - 1, 1) = " " then
                stop_at = j
                break
            end if
            if c = "[" or c = "," then
                at_start = depth > 0
            else if c != " " then
                at_start = false
            end if
            j = j + 1
        end while
        if quote != "" then
            return { ok: false, error: "a quoted value is never closed" }
        end if
        if depth != 0 then
            return { ok: false, error: "a [list] is never closed" }
        end if
        value = mid(s, i, stop_at - i)
        value = _rtrim(value)
        return { ok: true, error: "", at: i, length: len(value), value: value }
    end function

    function _rtrim(s)
        n = len(s)
        while n > 0 and mid(s, n - 1, 1) = " "
            n = n - 1
        end while
        return mid(s, 0, n)
    end function

    ' Indentation must hang off a field with no value. A block holds `- item`
    ' lines or `child: value` lines, not both, and a child with no value may
    ' hold one list of `- item` lines indented under it. Nothing deeper.
    function _check_shape(rows)
        owner = ""
        child_indent = -1
        block_kind = ""
        sub_owner = ""
        item_indent = -1
        ln = 1
        for each row in rows
            ln = ln + 1
            if row.kind = "field" then
                owner = "" if row.value != "" else row.key
                child_indent = -1
                block_kind = ""
                sub_owner = ""
            else if row.kind = "item" or row.kind = "child" then
                if owner = "" then
                    return { ok: false, line: ln, error: "an indented line belongs under a `key:` with nothing after the colon" }
                end if
                if child_indent = -1 then
                    child_indent = row.indent
                end if
                if row.indent = child_indent then
                    if block_kind = "" then
                        block_kind = row.kind
                    else if block_kind != row.kind then
                        return { ok: false, line: ln, error: "the block under '" + owner + "' mixes `- item` lines and `key: value` lines" }
                    end if
                    sub_owner = row.key if row.kind = "child" and row.value = "" else ""
                    item_indent = -1
                else if row.indent > child_indent then
                    if row.kind != "item" or sub_owner = "" then
                        return { ok: false, line: ln, error: "this line nests a second level under '" + owner + "', which is not taken" }
                    end if
                    if item_indent = -1 then
                        item_indent = row.indent
                    else if row.indent != item_indent then
                        return { ok: false, line: ln, error: "this line's indentation differs from the lines above it in the same list" }
                    end if
                else
                    return { ok: false, line: ln, error: "this line's indentation differs from the lines above it in the same block" }
                end if
            end if
        end for
        return { ok: true, line: 0, error: "" }
    end function

    ' The value of an indented block starting at `i`: an array for `- item`
    ' lines, a record for `child: value` lines, where a child with no value
    ' followed by deeper `- item` lines holds that list. Returns { value, next }.
    function _block(rows, i)
        items = []
        children = {}
        kind = ""
        level = -1
        while i < count(rows) and rows[i].kind != "field"
            row = rows[i]
            if row.kind = "item" or row.kind = "child" then
                if level = -1 then
                    level = row.indent
                end if
            end if
            if row.kind = "item" and row.indent = level then
                kind = "list"
                items = append(items, _value(row.value))
                i = i + 1
            else if row.kind = "child" then
                kind = "record"
                if row.value = "" then
                    sub = []
                    j = i + 1
                    has_list = false
                    while j < count(rows) and rows[j].kind != "field" and (rows[j].kind != "child" or rows[j].indent > level)
                        if rows[j].kind = "item" and rows[j].indent > level then
                            has_list = true
                            sub = append(sub, _value(rows[j].value))
                        end if
                        j = j + 1
                    end while
                    children[row.key] = sub if has_list else ""
                    i = j
                else
                    children[row.key] = _value(row.value)
                    i = i + 1
                end if
            else
                i = i + 1
            end if
        end while
        if kind = "list" then
            return { value: items, next: i }
        else if kind = "record" then
            return { value: children, next: i }
        end if
        return { value: "", next: i }
    end function

    ' A value's text into a string or an array of strings.
    function _value(text)
        if starts_with(text, "[") and ends_with(text, "]") then
            inner = trim(mid(text, 1, len(text) - 2))
            if inner = "" then
                return []
            end if
            out = []
            for each part in _split_list(inner)
                out = append(out, _unquote(trim(part)))
            end for
            return out
        end if
        return _unquote(text)
    end function

    ' Split a list's inside on the commas that are not inside quotes.
    function _split_list(inner)
        parts = []
        start = 0
        quote = ""
        j = 0
        while j < len(inner)
            c = mid(inner, j, 1)
            if quote != "" then
                if c = quote then
                    quote = ""
                end if
            else if c = chr(34) or c = "'" then
                quote = c
            else if c = "," then
                parts = append(parts, mid(inner, start, j - start))
                start = j + 1
            end if
            j = j + 1
        end while
        parts = append(parts, mid(inner, start, len(inner) - start))
        return parts
    end function

    function _unquote(text)
        if len(text) >= 2 then
            first = mid(text, 0, 1)
            last = mid(text, len(text) - 1, 1)
            if first = chr(34) and last = chr(34) then
                inner = mid(text, 1, len(text) - 2)
                return replace(replace(inner, chr(92) + chr(34), chr(34)), chr(92) + chr(92), chr(92))
            end if
            if first = "'" and last = "'" then
                return replace(mid(text, 1, len(text) - 2), "''", "'")
            end if
        end if
        return text
    end function

    ' A value into its one-line text: a string, quoted only when it must be;
    ' a number or boolean as written; an array as a [list].
    function _format(value)
        t = type(value)
        if t = "array" then
            parts = []
            for each v in value
                parts = append(parts, _format(v))
            end for
            return "[" + join(parts, ", ") + "]"
        end if
        if t = "boolean" then
            return "true" if value else "false"
        end if
        if t != "string" then
            return string(value)
        end if
        if _needs_quotes(value) then
            return chr(34) + replace(replace(value, chr(92), chr(92) + chr(92)), chr(34), chr(92) + chr(34)) + chr(34)
        end if
        return value
    end function

    function _needs_quotes(s)
        if s = "" then
            return false
        end if
        if trim(s) != s or find(s, " #") != nothing or find(s, ": ") != nothing or find(s, ",") != nothing then
            return true
        end if
        first = mid(s, 0, 1)
        return contains(["[", "]", "{", "}", "#", "&", "*", "!", "|", ">", "'", chr(34), "-", "%", "@", "`"], first)
    end function

end library
