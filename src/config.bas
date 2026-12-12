' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' config -- where Market Router keeps its state and how it is tuned.
'
' Precedence is environment (MARKET_ROUTER_*), then the settings file
' (~/.config/market-router/settings.md, YAML front matter; MARKET_ROUTER_SETTINGS
' names another), then the default. A settings file that does not parse is
' reported in `cfg.problem` and never stops the program. No key or token is
' ever read from here: the service token lives in its own 0600 file in the
' state directory, and model API keys stay in the environment.
library config

    load frontmatter from "frontmatter.bas"

    function defaults()
        return {
            state_dir: "state",
            contracts_dir: "docs/contracts",
            mock_dir: "tests/fixtures/mock",
            address: "127.0.0.1",
            port: "7420",
            provider: "claude-code",
            ollama_url: "http://localhost:11434",
            ollama_model: "llama3.1:8b",
            claude_model: "",
            claude_command: "claude",
            anthropic_model: "claude-sonnet-5-5",
            openai_model: "",
            price_anthropic: "",
            price_openai: "",
            max_output_tokens: "8192",
            provider_judgment: "",
            provider_bulk: "",
            provider_research: "",
            model_judgment: "",
            model_bulk: "",
            model_research: "",
            concurrency: "2",
            run_timeout: "600",
            retry_backoff: "5",
            web_sources: "on",
            excerpt_chars: "500",
            embed_model: "",
            max_request_bytes: "1048576",
            budget_judgment: "2.00",
            budget_bulk: "0.50",
            budget_research: "5.00"
        }
    end function

    ' The names a settings file or the environment may set, in one place so
    ' a misspelling is refused rather than ignored.
    function names()
        return keys(config.defaults())
    end function

    ' The environment variable for a setting: MARKET_ROUTER_STATE names the
    ' state directory; every other setting is its own name in upper case.
    function env_name(k)
        if k = "state_dir" then
            return "STATE"
        end if
        return upper(k)
    end function

    function settings_path()
        given = env("MARKET_ROUTER_SETTINGS")
        if not is_unknown(given) and trim(given) != "" then
            return trim(given)
        end if
        home = default(env("HOME"), "/tmp")
        return join_path(join_path(join_path(home, ".config"), "market-router"), "settings.md")
    end function

    ' Defaults, then the settings file, then the environment. Every value is
    ' text here; `build` converts the few that are numbers.
    function settings(path)
        out = config.defaults()
        problem = ""
        f{file} = path
        if exists(f) then
            doc = frontmatter.parse(read(f))
            if not doc.ok then
                problem = path + ":" + string(doc.line) + ": " + doc.error
            else
                fields = frontmatter.fields(doc)
                for each k in keys(fields)
                    if not contains(config.names(), k) then
                        problem = path + ": '" + k + "' is not a setting Market Router reads"
                    else if type(fields[k]) = "string" and fields[k] != "" then
                        out[k] = fields[k]
                    end if
                end for
            end if
        end if
        for each k in config.names()
            v = env("MARKET_ROUTER_" + config.env_name(k))
            if not is_unknown(v) and trim(v) != "" then
                out[k] = trim(v)
            end if
        end for
        out.problem = problem
        return out
    end function

    function build()
        s = config.settings(config.settings_path())
        state_dir = s.state_dir
        return {
            state_dir: state_dir,
            db_path: join_path(state_dir, "market-router.gsql"),
            token_path: join_path(state_dir, "service.token"),
            secret_path: join_path(state_dir, "mcp_session.key"),
            contracts_dir: s.contracts_dir,
            mock_dir: s.mock_dir,
            address: s.address,
            port: number(s.port),
            provider: s.provider,
            ollama_url: s.ollama_url,
            ollama_model: s.ollama_model,
            claude_model: s.claude_model,
            claude_command: s.claude_command,
            anthropic_model: s.anthropic_model,
            openai_model: s.openai_model,
            prices: { anthropic: s.price_anthropic, openai: s.price_openai },
            max_output_tokens: number(s.max_output_tokens),
            ladder: {
                judgment: { provider: s.provider_judgment, model: s.model_judgment },
                bulk: { provider: s.provider_bulk, model: s.model_bulk },
                research: { provider: s.provider_research, model: s.model_research }
            },
            concurrency: number(s.concurrency),
            run_timeout: number(s.run_timeout),
            retry_backoff: number(s.retry_backoff),
            web_sources: lower(s.web_sources) != "off",
            excerpt_chars: number(s.excerpt_chars),
            embed_model: s.embed_model,
            max_request_bytes: number(s.max_request_bytes),
            budgets: { judgment: s.budget_judgment, bulk: s.budget_bulk, research: s.budget_research },
            problem: s.problem
        }
    end function

    ' The model ladder of design §6.2: a task class names its provider and
    ' model in settings (provider_judgment, model_judgment, ...); an empty
    ' one falls back to `provider` and that provider's own model setting.
    function provider_for(cfg, task_class)
        rung = cfg.ladder[task_class]
        if is_record(rung) and rung.provider != "" then
            return rung.provider
        end if
        return cfg.provider
    end function

    ' The model a run on `provider` uses for `task_class`. The ladder's model
    ' applies only when the run is on the ladder's provider for that class.
    function model_for(cfg, provider, task_class)
        rung = cfg.ladder[task_class]
        if is_record(rung) and rung.model != "" and config.provider_for(cfg, task_class) = provider then
            return rung.model
        end if
        if provider = "ollama" then
            return cfg.ollama_model
        end if
        if provider = "anthropic" then
            return cfg.anthropic_model
        end if
        if provider = "openai" then
            return cfg.openai_model
        end if
        if provider = "claude-code" then
            return cfg.claude_model if cfg.claude_model != "" else "default"
        end if
        return "mock"
    end function

    ' A paid API provider's price, from its setting "INPUT/OUTPUT" in US
    ' dollars per million tokens ("3/15"): { input, output }, or nothing when
    ' unset or unreadable. Without one a run's cost, and so its budget,
    ' cannot be known, and the run is refused.
    function price(cfg, provider)
        text = trim(string(default(cfg.prices[provider], "")))
        if is_unknown(match(text, "^[0-9]+([.][0-9]+)?/[0-9]+([.][0-9]+)?$")) then
            return nothing
        end if
        parts = split(text, "/")
        return { input: number(parts[0]), output: number(parts[1]) }
    end function

    function budget_for(cfg, task_class)
        b = cfg.budgets[task_class]
        if is_unknown(b) then
            return cfg.budgets.judgment
        end if
        return b
    end function

end library
