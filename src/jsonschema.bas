' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' jsonschema -- a validator for the JSON Schema subset the contracts use.
'
' The stdlib has none (docs/findings.md). This covers: type (object, array,
' string, number, integer, boolean, null), required, properties,
' additionalProperties false, enum, items, minItems, maxItems, minimum,
' maximum, minLength, maxLength, and `$ref` to `#/$defs/<name>` in the root.
' Anything else in a schema is ignored, never refused, so a contract may
' carry a keyword for the model's benefit that this does not check.
library jsonschema

    ' Every problem as "path: reason". Empty when the value conforms.
    function check(schema, value)
        return jsonschema._check(schema, value, "$", schema)
    end function

    function _check(schema, value, path, root)
        s = jsonschema._resolve(schema, root)
        out = []
        t = s["type"]
        if is_string(t) then
            if not jsonschema._is_type(t, value) then
                return [path + ": expected " + t + ", got " + jsonschema._kind(value)]
            end if
        end if
        e = s["enum"]
        if is_array(e) then
            if not contains(e, value) then
                out = append(out, path + ": '" + string(value) + "' is not one of " + json_encode(e))
            end if
        end if
        if is_record(value) then
            req = s["required"]
            if is_array(req) then
                for each k in req
                    if not has(value, k) then
                        out = append(out, path + ": missing required field '" + k + "'")
                    end if
                end for
            end if
            props = s["properties"]
            if is_record(props) then
                for each k in keys(value)
                    if has(props, k) then
                        out = concat(out, jsonschema._check(props[k], value[k], path + "." + k, root))
                    else if default(s["additionalProperties"], true) = false then
                        out = append(out, path + ": unexpected field '" + k + "'")
                    end if
                end for
            end if
        end if
        if is_array(value) then
            n = count(value)
            if is_number(s["minItems"]) and n < s["minItems"] then
                out = append(out, path + ": fewer than " + string(s["minItems"]) + " items")
            end if
            if is_number(s["maxItems"]) and n > s["maxItems"] then
                out = append(out, path + ": more than " + string(s["maxItems"]) + " items")
            end if
            items = s["items"]
            if is_record(items) then
                for each v, i in value
                    out = concat(out, jsonschema._check(items, v, path + "[" + string(i) + "]", root))
                end for
            end if
        end if
        if is_number(value) then
            if is_number(s["minimum"]) and value < s["minimum"] then
                out = append(out, path + ": " + string(value) + " is below " + string(s["minimum"]))
            end if
            if is_number(s["maximum"]) and value > s["maximum"] then
                out = append(out, path + ": " + string(value) + " is above " + string(s["maximum"]))
            end if
        end if
        if is_string(value) then
            if is_number(s["minLength"]) and len(value) < s["minLength"] then
                out = append(out, path + ": shorter than " + string(s["minLength"]))
            end if
            if is_number(s["maxLength"]) and len(value) > s["maxLength"] then
                out = append(out, path + ": longer than " + string(s["maxLength"]))
            end if
        end if
        return out
    end function

    function _resolve(schema, root)
        ref = schema["$ref"]
        if not is_string(ref) then
            return schema
        end if
        if not starts_with(ref, "#/$defs/") then
            error { message: "jsonschema: only #/$defs/<name> references are read, not " + ref, source: "jsonschema", code: 65 }
        end if
        name = mid(ref, 8, len(ref))
        defs = root["$defs"]
        if not is_record(defs) or not has(defs, name) then
            error { message: "jsonschema: no definition '" + name + "'", source: "jsonschema", code: 65 }
        end if
        return defs[name]
    end function

    function _kind(value)
        if is_nothing(value) or is_unknown(value) then
            return "null"
        end if
        if is_record(value) then
            return "object"
        end if
        return type(value)
    end function

    function _is_type(t, value)
        if t = "object" then
            return is_record(value)
        else if t = "array" then
            return is_array(value)
        else if t = "string" then
            return is_string(value)
        else if t = "number" then
            return is_number(value) and type(value) != "boolean"
        else if t = "integer" then
            return is_number(value) and type(value) != "boolean" and floor(value) = value
        else if t = "boolean" then
            return type(value) = "boolean"
        else if t = "null" then
            return is_nothing(value) or is_unknown(value)
        end if
        return true
    end function

end library
