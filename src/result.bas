' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' result -- the one shape every operation answers with.
'
'   { ok, outcome, message, errors, data, needed }
'
' `outcome` is a word a transport branches on without parsing a sentence:
'   ok               it worked; `data` is the answer
'   unauthenticated  no identity was presented
'   forbidden        the caller's permission is below `needed`
'   not_found        the thing named does not exist
'   invalid          the input was refused; `message` and/or `errors` say why
'   conflict         the request is fine but the state forbids it now
'   unready          the installation cannot do it yet
'   failed           it was attempted and did not work; `message` says why
library result

    function ok(data)
        return { ok: true, outcome: "ok", message: "", errors: [], data: data, needed: "" }
    end function

    function fail(outcome, message)
        return { ok: false, outcome: outcome, message: string(message), errors: [], data: nothing, needed: "" }
    end function

    function invalid(errors)
        msg = ""
        if count(errors) > 0 then
            msg = errors[0]
        end if
        return { ok: false, outcome: "invalid", message: msg, errors: errors, data: nothing, needed: "" }
    end function

    function not_found(message)
        return result.fail("not_found", message)
    end function

    function conflict(message)
        return result.fail("conflict", message)
    end function

    function denied(outcome, needed)
        return { ok: false, outcome: outcome, message: "", errors: [], data: nothing, needed: needed }
    end function

end library
