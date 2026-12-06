# Static command scanner. Never opens operands or evaluates shell text.
# Output is a fixed completion marker, never the command or a filename.
# Limits: dynamic paths, aliases, arbitrary programs/wrappers and shell grammar
# beyond basic words/operators are not resolved. Shell heredocs fail closed.
function normalize_path(s) {
    s = tolower(s)
    gsub(/\/\/+/, "/", s)
    while (gsub(/\/[.]\//, "/", s)) ;
    return s
}
function sensitive(s) {
    s = normalize_path(s)
    return s ~ /(^|\/)[.](npmrc|netrc|pypirc|pnpmrc|git-credentials)$/ ||
        s ~ /(^|\/)[.]aws\/credentials$/ ||
        s ~ /(^|\/)[.]docker\/config[.]json$/ ||
        s ~ /(^|\/)[.]config\/gh\/hosts[.]yml$/ ||
        s ~ /(^|\/)([.]config\/)?pnpm\/rc$/ ||
        s ~ /^\$(\{pnpm_home\}|pnpm_home|\{xdg_config_home\}\/pnpm|xdg_config_home\/pnpm)\/rc$/
}
function env_file(s) {
    s = normalize_path(s)
    if (s ~ /(^|\/)[.]env([.][^\/]+)?[.](example|sample|template)$/) return 0
    if (s ~ /(^|\/)[.]dev[.]vars([.][^\/]+)?[.](example|sample|template)$/) return 0
    return s ~ /(^|\/)[.]env([.*?\[{][^\/]*)?$/ ||
        s ~ /(^|\/)[.]dev[.]vars([.*?\[{][^\/]*)?$/
}
# Character classes split literals that overlap public-sync forbidden patterns.
function has_secret_prefix(p,    raw, lp) {
    raw = p
    gsub(/\\-/, "-", raw)
    gsub(/\\_/, "_", raw)
    gsub(/\\\(/, "(", raw)
    gsub(/\\\)/, ")", raw)
    gsub(/\\\|/, "|", raw)
    if (raw ~ /(^|[^A-Za-z0-9]|\\[A-Za-z])(AKIA|AIza)/) return 1
    lp = tolower(raw)
    if (lp ~ /(sk[-]proj[-]|sk[-]ant[-]|sk[-]svcacct[-]|sk[-]admin[-]|sk[-]or[-]v1[-])/) return 1
    if (lp ~ /((sk|rk)[_](live|test)[_]|whsec[_]|github[_]pat[_]|sb[_]secret[_]|lin[_]api[_]|sntry[su][_]|do[po][_]v1[_]|shp(at|ca|pa)[_]|glpat[-]|pplx[-])/) return 1
    if (lp ~ /(^|[^a-z0-9]|\\[a-z])(gh[opsur][_]|xox[bpar][-]|xapp[-]|sbp[_]|gsk[_])/) return 1
    if (lp ~ /(^|[^a-z0-9]|\\[a-z])(sk|rk)[-_]\([^)]*(proj|ant|svcacct|admin|or[-]v1|live|test)/) return 1
    if (lp ~ /\((sk\|rk|rk\|sk)\)[_]\(?[^)]*(live|test)/) return 1
    if (lp ~ /(^|[^a-z0-9]|\\[a-z])gh\[[opsur]+\][_]/) return 1
    return 0
}
function base(s) { sub(/^.*\//, "", s); return s }
function searcher(s) { return s ~ /^(grep|egrep|fgrep|rg)$/ }
function reader(s) {
    return s ~ /^(cat|less|more|head|tail|sed|awk|gawk|cut|sort|uniq|nl|tac|bat|jq|yq|strings|xxd|base64)$/
}
function shell(s) { return s ~ /^(bash|sh|zsh|dash|ksh)$/ }
function searcher_short_takes_arg(kind, opt) {
    if (kind == "rg") return opt ~ /^[mABCgtTrMjdE]$/
    if (kind == "git-grep") return opt ~ /^[mABC]$/
    return opt ~ /^[mABCdD]$/
}
function searcher_long_takes_arg(kind, v) {
    if (kind == "rg") {
        return v ~ /^--(max-count|after-context|before-context|context|context-separator|dfa-size-limit|regex-size-limit|hyperlink-format|glob|iglob|type|type-not|type-add|type-clear|replace|max-columns|threads|max-depth|encoding|color|colors|engine|field-context-separator|field-match-separator|max-filesize|path-separator|pre|pre-glob|sort|sortr|ignore-file|hostname-bin)$/
    }
    if (kind == "git-grep") {
        return v ~ /^--(max-count|after-context|before-context|context|max-depth|threads|parent-basename)$/
    }
    return v ~ /^--(max-count|after-context|before-context|devices|directories|binary-files|label|include|exclude|exclude-dir|exclude-from|group-separator)$/
}
function scan_searcher(d, kind, start_idx, leading_cred, leading_env,
    j, v, k, opt, rest, val, so_l, so_L, so_c, so_q, so_other, safe_out,
    need_pat, expect, redirection, end_opts, saw_pos, first_pos, has_first_pos,
    saw_cred, saw_env_data, saw_env_pfile, saw_secret_pat) {
    so_l = 0; so_L = 0; so_c = 0; so_q = 0; so_other = 0
    need_pat = 1; expect = ""; redirection = ""; end_opts = 0; saw_pos = 0
    first_pos = ""; has_first_pos = 0
    saw_cred = leading_cred; saw_env_data = leading_env; saw_env_pfile = 0; saw_secret_pat = 0
    for (j = start_idx; j <= count[d]; j++) {
        v = words[d,j]
        if (v ~ /^[0-9]+$/ && j < count[d] && words[d,j+1] ~ /^(<|>|>>|>&|<&|<<|<<-)$/) continue
        if (v == "<") { redirection = "<"; continue }
        if (v ~ /^(>|>>|>&|<&|<<|<<-)$/) { redirection = v; continue }
        if (redirection != "") {
            if (redirection == "<") {
                if (sensitive(v)) saw_cred = 1
                if (env_file(v)) saw_env_data = 1
            }
            redirection = ""; continue
        }
        if (expect == "skip") { expect = ""; continue }
        if (expect == "pat") {
            if (has_secret_prefix(v)) saw_secret_pat = 1
            need_pat = 0; expect = ""; continue
        }
        if (expect == "pfile") {
            if (sensitive(v)) saw_cred = 1
            if (env_file(v)) saw_env_pfile = 1
            need_pat = 0; expect = ""; continue
        }
        if (!end_opts) {
            if (v == "--") { end_opts = 1; continue }
            if (kind == "git-grep" && v ~ /^(\(|\)|--and|--or|--not)$/) continue
            if (v ~ /^--/) {
                if (v == "--files-with-matches" || (kind == "git-grep" && v == "--name-only")) {
                    if (!saw_pos) so_l = 1
                    continue
                }
                if (v == "--files-without-match") {
                    if (!saw_pos) so_L = 1
                    continue
                }
                if (v == "--count") {
                    if (!saw_pos) so_c = 1
                    continue
                }
                if (v == "--quiet" || v == "--silent") {
                    if (!saw_pos) so_q = 1
                    continue
                }
                if (kind == "rg" && v == "--count-matches") {
                    if (!saw_pos) so_other = 1
                    continue
                }
                if (kind == "rg" && v == "--json") {
                    so_l = 0; so_L = 0; so_c = 0; so_q = 0; so_other = 0
                    continue
                }
                if (kind == "git-grep") {
                    if (v == "--no-files-with-matches" || v == "--no-name-only") { so_l = 0; continue }
                    if (v == "--no-files-without-match") { so_L = 0; continue }
                    if (v == "--no-count") { so_c = 0; continue }
                    if (v == "--no-quiet") { so_q = 0; continue }
                }
                if (v == "--regexp") {
                    if (has_first_pos) {
                        if (sensitive(first_pos)) saw_cred = 1
                        if (env_file(first_pos)) saw_env_data = 1
                        has_first_pos = 0
                    }
                    expect = "pat"; need_pat = 0; continue
                }
                if (v ~ /^--regexp=/) {
                    if (has_first_pos) {
                        if (sensitive(first_pos)) saw_cred = 1
                        if (env_file(first_pos)) saw_env_data = 1
                        has_first_pos = 0
                    }
                    val = v; sub(/^--regexp=/, "", val)
                    if (has_secret_prefix(val)) saw_secret_pat = 1
                    need_pat = 0; continue
                }
                if (v == "--file") {
                    if (has_first_pos) {
                        if (sensitive(first_pos)) saw_cred = 1
                        if (env_file(first_pos)) saw_env_data = 1
                        has_first_pos = 0
                    }
                    expect = "pfile"; need_pat = 0; continue
                }
                if (v ~ /^--file=/) {
                    if (has_first_pos) {
                        if (sensitive(first_pos)) saw_cred = 1
                        if (env_file(first_pos)) saw_env_data = 1
                        has_first_pos = 0
                    }
                    val = v; sub(/^--file=/, "", val)
                    if (sensitive(val)) saw_cred = 1
                    if (env_file(val)) saw_env_pfile = 1
                    need_pat = 0; continue
                }
                if (kind == "grep" && v == "--context") {
                    if (j < count[d] && words[d,j+1] ~ /^[0-9]+$/) expect = "skip"
                    continue
                }
                if (searcher_long_takes_arg(kind, v)) { expect = "skip"; continue }
                continue
            }
            if (v ~ /^-[^-]/) {
                if (v ~ /^-[0-9]+$/) continue
                for (k = 2; k <= length(v); k++) {
                    opt = substr(v, k, 1)
                    rest = substr(v, k + 1)
                    if (opt == "e") {
                        if (has_first_pos) {
                            if (sensitive(first_pos)) saw_cred = 1
                            if (env_file(first_pos)) saw_env_data = 1
                            has_first_pos = 0
                        }
                        need_pat = 0
                        if (rest != "") {
                            if (has_secret_prefix(rest)) saw_secret_pat = 1
                        } else {
                            expect = "pat"
                        }
                        break
                    }
                    if (opt == "f") {
                        if (has_first_pos) {
                            if (sensitive(first_pos)) saw_cred = 1
                            if (env_file(first_pos)) saw_env_data = 1
                            has_first_pos = 0
                        }
                        need_pat = 0
                        if (rest != "") {
                            if (sensitive(rest)) saw_cred = 1
                            if (env_file(rest)) saw_env_pfile = 1
                        } else {
                            expect = "pfile"
                        }
                        break
                    }
                    if (kind == "git-grep" && opt == "O") {
                        break
                    }
                    if (searcher_short_takes_arg(kind, opt)) {
                        if (rest == "") expect = "skip"
                        break
                    }
                    if (!saw_pos) {
                        if (opt == "l") so_l = 1
                        else if (opt == "L" && kind != "rg") so_L = 1
                        else if (opt == "c") so_c = 1
                        else if (opt == "q") so_q = 1
                    }
                }
                continue
            }
        }
        saw_pos = 1
        if (need_pat) {
            first_pos = v; has_first_pos = 1
            need_pat = 0; continue
        }
        if (sensitive(v)) saw_cred = 1
        if (env_file(v)) saw_env_data = 1
    }
    if (has_first_pos && has_secret_prefix(first_pos)) saw_secret_pat = 1
    safe_out = (so_l || so_L || so_c || so_q || so_other)
    if (saw_cred) blocked_cred = 1
    if (saw_env_pfile) blocked_env = 1
    if (saw_env_data && !safe_out) blocked_env = 1
    if (saw_secret_pat && !safe_out) blocked_search = 1
}
function word(d, s) { words[d, ++count[d]] = s }
function flush(d,    i,j,k,c,v,opt,rest,pattern,skip,file_skip,end_opts,jq_args,redirection,leading_cred,leading_env,git_sub,val) {
    i = 1
    while (i <= count[d]) {
        v = words[d,i]; c = base(v)
        if (v ~ /^[0-9]+$/ && words[d,i+1] ~ /^(<|>|>>|>&|<&)$/) { i++; continue }
        if (v ~ /^(<|>|>>|>&|<&)$/ && i < count[d]) {
            if (v == "<") {
                if (sensitive(words[d,i+1])) leading_cred = 1
                if (env_file(words[d,i+1])) leading_env = 1
            }
            i += 2; continue
        }
        if (c ~ /^(timeout|gtimeout)$/) {
            i++
            while (words[d,i] ~ /^-/) {
                if (words[d,i] ~ /^(-k|-s|--kill-after|--signal)$/) i++
                i++
            }
            if (words[d,i] ~ /^[0-9.]+[smhd]?$/) i++
            continue
        }
        if (v ~ /^[A-Za-z_][A-Za-z0-9_]*=/ || c ~ /^(env|command|exec|sudo|time|nohup)$/ ||
            v ~ /^(if|then|elif|else|while|do|!|\{)$/) { i++; continue }
        if (v ~ /^-/) {
            if (v ~ /^(-u|-g|--user|--group)$/) i++
            i++; continue
        }
        break
    }
    c = base(words[d,i])
    # zsh READNULLCMD displays a bare input redirect even outside substitution.
    if (c == "") {
        if (leading_cred) blocked_cred = 1
        if (leading_env) blocked_env = 1
    }
    if (shell(c)) {
        if (heredoc[d] != "") uncertain = 1
        for (j = i + 1; j <= count[d]; j++) {
            v = words[d,j]
            if (v ~ /^-[A-Za-z]*c[A-Za-z]*$/ && j < count[d]) {
                scan(words[d,j+1], d+1); break
            }
        }
    }
    if (c == "git") {
        git_sub = ""
        j = i + 1
        while (j <= count[d]) {
            v = words[d,j]
            if (v ~ /^[0-9]+$/ && j < count[d] && words[d,j+1] ~ /^(<|>|>>|>&|<&|<<|<<-)$/) { j++; continue }
            if (v ~ /^(<|>|>>|>&|<&|<<|<<-)$/ && j < count[d]) {
                if (v == "<") {
                    if (sensitive(words[d,j+1])) leading_cred = 1
                    if (env_file(words[d,j+1])) leading_env = 1
                }
                j += 2; continue
            }
            if (v ~ /^(-C|-c|--git-dir|--work-tree|--namespace|--super-prefix|--config-env)$/) {
                j += 2; continue
            }
            if (v ~ /^-/) { j++; continue }
            git_sub = v; break
        }
        if (git_sub == "grep") {
            scan_searcher(d, "git-grep", j + 1, leading_cred, leading_env)
        }
    } else if (searcher(c)) {
        scan_searcher(d, (c == "rg" ? "rg" : "grep"), i + 1, leading_cred, leading_env)
    } else if (reader(c)) {
        if (leading_cred) blocked_cred = 1
        if (leading_env) blocked_env = 1
        pattern = (c ~ /^(sed|awk|gawk|jq|yq)$/)
        skip = 0; file_skip = 0; end_opts = 0; jq_args = 0; redirection = ""
        for (j = i + 1; j <= count[d]; j++) {
            v = words[d,j]
            if (v ~ /^[0-9]+$/ && j < count[d] && words[d,j+1] ~ /^(<|>|>>|>&|<&|<<|<<-)$/) continue
            if (v ~ /^(>|>>|>&|<&|<<|<<-)$/) { redirection = v; continue }
            if (v == "<") { redirection = v; continue }
            if (redirection != "") {
                if (redirection == "<") {
                    if (sensitive(v)) blocked_cred = 1
                    if (env_file(v)) blocked_env = 1
                }
                redirection = ""; continue
            }
            if (file_skip > 0) {
                file_skip--
                if (file_skip == 0) {
                    if (sensitive(v)) blocked_cred = 1
                    if (env_file(v)) blocked_env = 1
                }
                continue
            }
            if (skip > 0) { skip--; continue }
            if (!end_opts) {
                if (v == "--") { end_opts = 1; continue }
                if (c == "jq" && v ~ /^--(args|jsonargs)$/) { jq_args = 1; continue }
                if (c == "jq" && v ~ /^--(arg|argjson)$/) { skip = 2; continue }
                if (c == "jq" && v ~ /^--(slurpfile|rawfile|argfile)$/) { file_skip = 2; continue }
                if (c == "jq" && v ~ /^(--library-path|--indent)$/) { skip = 1; continue }
                if (c == "yq" && v ~ /^(--input-format|--output-format|--indent)$/) { skip = 1; continue }
                if (c == "cut" && v ~ /^(-d|-f|-b|-c)$/) { skip = 1; continue }
                # --file/--from-file reads a pattern/program from a file for scriptable readers.
                if (c ~ /^(sed|awk|gawk|jq|yq)$/ && v ~ /^(--file|--from-file)$/) { pattern = 0; file_skip = 1; continue }
                if (c ~ /^(sed|awk|gawk|jq|yq)$/ && v ~ /^(--file=|--from-file=).+/) {
                    val = v
                    sub(/^(--file=|--from-file=)/, "", val)
                    if (sensitive(val)) blocked_cred = 1
                    if (env_file(val)) blocked_env = 1
                    pattern = 0; continue
                }
                if (c == "sed" && v == "--expression") { skip = 1; pattern = 0; continue }
                if (c == "sed" && v ~ /^--expression=/) { pattern = 0; continue }
                if (c ~ /^(sed|awk|gawk|jq|yq)$/ && v ~ /^-[^-]/) {
                    for (k = 2; k <= length(v); k++) {
                        opt = substr(v, k, 1)
                        rest = substr(v, k + 1)
                        if (opt == "f") {
                            pattern = 0
                            if (rest != "") {
                                if (sensitive(rest)) blocked_cred = 1
                                if (env_file(rest)) blocked_env = 1
                            } else {
                                file_skip = 1
                            }
                            break
                        }
                        if (c == "sed" && opt == "e") {
                            pattern = 0
                            if (rest == "") skip = 1
                            break
                        }
                        if ((c ~ /^(awk|gawk)$/ && opt ~ /^[Fv]$/) ||
                            (c == "jq" && opt == "L") ||
                            (c == "yq" && opt ~ /^[poI]$/)) {
                            if (rest == "") skip = 1
                            break
                        }
                    }
                    continue
                }
                if (v ~ /^(-n|-c|--lines|--bytes)$/ && c ~ /^(head|tail)$/) {
                    skip = 1; continue
                }
                if (v ~ /^-/) continue
            }
            if (jq_args) continue
            if (pattern) { pattern = 0; continue }
            if (sensitive(v)) blocked_cred = 1
            if (env_file(v)) blocked_env = 1
        }
    }
    for (j = 1; j <= count[d]; j++) delete words[d,j]
    count[d] = 0
}
# Locate a command substitution's closing parenthesis without interpreting quoted
# heredoc data as shell punctuation. Delimiter queues are private to each nesting
# level. The main scanner still inspects executable substitutions in those bodies.
function sub_end(s,p,nest,    n,depth,ch,q,k,hd,hn,hs,line,e,strip,prev) {
    if (nest > 4) return 0
    n = length(s); depth = 1; q = ""; hn = 0
    while (p <= n) {
        ch = substr(s,p,1)
        if (q == "\047") { if (ch == q) q = ""; p++; continue }
        if (ch == "\\") { p += 2; continue }
        if (ch == "\"") { q = (q == "\"" ? "" : "\""); p++; continue }
        if (ch == "$" && substr(s,p+1,1) == "(") {
            k = sub_end(s,p+2,nest+1); if (!k) return 0
            p = k+1; continue
        }
        if (ch == "`") {
            p++
            while (p <= n && substr(s,p,1) != "`") {
                if (substr(s,p,1) == "\\") p++
                p++
            }
            if (p > n) return 0
            p++; continue
        }
        if (q != "") { p++; continue }
        if (ch == "\047") { q = ch; p++; continue }
        prev = p > 1 ? substr(s,p-1,1) : ""
        if (ch == "#" && (p == 1 || prev ~ /[ \t\n;|&()]/)) {
            while (p <= n && substr(s,p,1) != "\n") p++
            continue
        }
        if (ch == "<" && substr(s,p+1,1) == "<" && substr(s,p+2,1) != "<") {
            p += 2; strip = 0
            if (substr(s,p,1) == "-") { strip = 1; p++ }
            while (substr(s,p,1) ~ /[ \t]/) p++
            hd = ""; q = ""
            while (p <= n) {
                ch = substr(s,p,1)
                if (ch == "\\" && q != "\047") { hd = hd substr(s,p+1,1); p += 2; continue }
                if (q != "") { if (ch == q) q = ""; else hd = hd ch; p++; continue }
                if (ch == "\047" || ch == "\"") { q = ch; p++; continue }
                if (ch ~ /[ \t\n;|&()<>]/) break
                hd = hd ch; p++
            }
            if (q != "" || hd == "") return 0
            delimiters[nest,++hn] = hd; tabs[nest,hn] = strip
            continue
        }
        if (ch == "\n" && hn) {
            for (hs = 1; hs <= hn; hs++) {
                while (p < n) {
                    e = index(substr(s,p+1),"\n")
                    line = e ? substr(s,p+1,e-1) : substr(s,p+1)
                    p += e ? e : n-p
                    if (tabs[nest,hs]) sub(/^\t+/,"",line)
                    if (line == delimiters[nest,hs]) break
                }
                if (line != delimiters[nest,hs]) return 0
            }
            hn = 0; p++; continue
        }
        if (ch == "(") depth++
        if (ch == ")" && --depth == 0) return p
        p++
    }
    return 0
}
# Quote-aware lexer. Normal heredoc bodies are data, shell heredocs are explicitly
# unsupported rather than silently skipped. Command substitutions are rescanned.
function scan(s,d,    p,n,ch,q,w,started,nextch,delim,e,line,op,k,inner,quoted) {
    if (d > 4) { uncertain = 1; return }
    n = length(s); w = ""; q = ""; started = 0; delim = ""
    for (p = 1; p <= n; p++) {
        ch = substr(s,p,1); nextch = substr(s,p+1,1)
        if (q == "\047") {
            if (ch == q) q = ""; else w = w ch
            continue
        }
        if (ch == "\\") {
            quoted = 1
            if (p == n) { uncertain = 1; break }
            if (q == "\"") {
                if (nextch == "$" || nextch == "`" || nextch == "\"" || nextch == "\\") w = w nextch
                else if (nextch != "\n") w = w "\\" nextch
            } else if (nextch != "\n") {
                w = w nextch
            }
            p++; started = 1; continue
        }
        if (ch == "\"") {
            quoted = 1
            if (q == "\"") q = ""; else q = "\""
            started = 1; continue
        }
        if (ch == "\047" && q == "") { quoted = 1; q = ch; started = 1; continue }
        if (ch == "`") {
            inner = ""
            for (k = p+1; k <= n && substr(s,k,1) != "`"; k++) inner = inner substr(s,k,1)
            if (k > n) { uncertain = 1; return }
            scan(inner,d+1); p = k; w = w "DYNAMIC"; started = 1; continue
        }
        if (ch == "$" && nextch == "(") {
            k = sub_end(s,p+2,d)
            if (!k) { uncertain = 1; return }
            inner = substr(s,p+2,k-p-2)
            scan(inner,d+1); p = k; w = w "DYNAMIC"; started = 1; continue
        }
        if (q != "") { w = w ch; continue }
        if (ch == "#" && !started) {
            while (p <= n && substr(s,p,1) != "\n") p++
            ch = "\n"
        }
        if (ch ~ /[ \t\n;|&()<>]/) {
            if (started) {
                word(d,w)
                if (delim != "") {
                    if (heredoc[d] != "") uncertain = 1
                    heredoc[d] = w; heredocquoted[d] = quoted; delim = ""
                }
                w = ""; started = 0; quoted = 0
            }
            if (ch == "<" || ch == ">") {
                op = ch
                if (nextch == ch) { op = op nextch; p++ }
                else if (nextch == "&") { op = op nextch; p++ }
                if (op == "<<" && substr(s,p+1,1) == "-") { op = "<<-"; p++ }
                # Bash here-string may contain command substitutions (handled above).
                if (op == "<<" && substr(s,p+1,1) == "<") { p++; op = "<" }
                word(d,op)
                if (op ~ /^<<-?$/) delim = op
                continue
            }
            if (ch ~ /[\n;|&()]/) {
                flush(d)
                if (ch == "\n" && heredoc[d] != "") {
                    while (p < n) {
                        e = index(substr(s,p+1),"\n")
                        line = e ? substr(s,p+1,e-1) : substr(s,p+1)
                        p += e ? e : n-p
                        sub(/^\t+/, "", line)
                        if (line == heredoc[d]) break
                        # Unquoted heredocs execute substitutions. Do not treat
                        # that body as inert data; conservatively stop candidates.
                        if (!heredocquoted[d] && line ~ /\$\(|`/) uncertain = 1
                    }
                    if (line != heredoc[d]) uncertain = 1
                    heredoc[d] = ""
                }
            }
        } else { w = w ch; started = 1 }
    }
    if (q != "" || delim != "") uncertain = 1
    if (started) word(d,w)
    flush(d)
    if (heredoc[d] != "") uncertain = 1
}
{ text = text $0 "\n" }
END {
    if (text == "") exit 2
    scan(text,1)
    if (uncertain) print "unavailable"
    else if (blocked_cred) print "blocked"
    else if (blocked_env) print "blocked-env"
    else if (blocked_search) print "blocked-secret-search"
    else print "clear"
}
