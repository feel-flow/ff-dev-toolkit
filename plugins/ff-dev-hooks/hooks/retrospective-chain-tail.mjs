// Decide, for one Stop event, whether the turn that just ended reached the
// workflow chain tail — the only point at which the automatic retrospective is
// owed (Issue `#1612` / OBS-187).
//
// Reads the Stop hook input JSON on stdin and writes exactly one state word to
// stdout:
//
//   active  — stop is already allowed (host re-entry flag, a retrospective
//             result in the final message or earlier in this turn span, or a
//             Codex host)
//   no-tail — the turn provably did NOT reach the chain tail, or an
//             Antigravity latest wake-up wave is paused on an active async wait
//             (background task or newly created subagent); stay silent
//   first   — block: the turn reached the chain tail, or the scan could not
//             decide (fail-closed toward the behavior this replaced)
//
// Exit 2 means "not an input this module recognises as a Stop event" —
// unparsable JSON, a non-object payload, a different `hook_event_name`, or a
// missing `stop_hook_active`. The caller treats that as fail-open, exactly as
// the inline parser it replaces did, and treats every OTHER non-zero exit as a
// module that would not run.
//
// WHY THIS RUNS ON Stop AND NOT ON UserPromptSubmit
// The chain tail is made of things the turn *does* (`/merge-cleanup`,
// `/ace-curate`, `gh pr merge`), so the evidence only exists once the turn is
// over. UserPromptSubmit fires before generation, when the transcript holds
// nothing of the turn it is about to introduce, so it cannot make this call —
// measured 2026-09-14, claude 2.1.x on macOS: the UserPromptSubmit input
// carries session_id / transcript_path / cwd / scratchpad_dir / prompt_id /
// permission_mode / hook_event_name / prompt (that adds scratchpad_dir to the
// 2026-09-10 list recorded in retrospective-context.sh), and the transcript at
// that moment ends at the previous turn. The pre-injection therefore keeps firing and
// simply stops demanding a status line; this hook is what decides.
//
// DIRECTION OF THE BIAS
// A false positive costs one continuation prompt (the behavior this replaced). A
// false negative silently drops a retrospective that was owed. So every
// uncertain branch — no transcript path, unreadable file, no turn boundary
// inside the read cap, unparsable line — resolves to `first`.
//
// One false-positive class is known and accepted for that reason: a Bash
// command that CONTAINS a command-position `gh pr merge` inside a quoted
// string, a here-document, or markdown inline code it is writing. The leading
// set cannot tell "runs the command" from "writes the three words" without a
// shell parser, so `echo "手順: ; gh pr merge --squash"` and
// `gh issue create --body '… `gh pr merge 1 --squash` …'` both read as a
// chain tail. The cost is one continuation prompt. Backtick is in the leading
// set because POSIX command substitution is an invocation (Issue `#1635`);
// markdown inline code uses the same character and therefore joins this class.
//
// Grok Build (measured 2026-10-18, grok 0.2.93) sends this same Stop input
// with no `model`, and `transcript_path` is not Claude JSONL. updates.jsonl is
// ACP `session/update`: a `user_message_chunk` is the turn boundary and a
// `tool_call` rawInput is evidence. chat_history.jsonl is top-level `content`
// / `tool_calls`, and `arguments` is a JSON string. Both are normalized into
// the Claude entry shape so the scan below stays the one decision. A
// `tool_call_update` (it carries tool output) and a row with a non-empty
// `synthetic_reason` are neither a boundary nor evidence. Adjacent user chunks
// are not a token stream: across 436 local sessions the only adjacent pairs
// (2) were a short prefix followed by the complete prompt, and
// `agent_message_chunk` was never adjacent. The newer prompt stays the
// boundary. Concatenate while the join is a tail command or still a prefix of one
// (`/retro` + `spec` + `tive`). A finished newer prompt replaces the older
// fragment. Joining every pair would turn `/retro` + `/retrospective` into a
// non-command. Agent text is not
// joined: a false "already delivered" drops the retrospective. Grok has no
// Skill tool, so `read_file` / `Read` of exactly
// `skills/{ace-curate,merge-cleanup,retrospective}/SKILL.md` is
// skill-execution evidence. Unrecognized transcripts still have no boundary
// and fail closed. `model` alone is not a host identity in either direction:
// grok and Claude Code before v2.1.345 omit it, and Claude Code v2.1.345 and
// later send it on Stop too (Issue `#3323`). See isCodexInput below.

import fs from "node:fs";

// Codex inputs carry `model`. Claude Code v2.1.345 and later carry it as well,
// together with a `context_window` object and without Codex's `turn_id`; reading
// those inputs as Codex silenced the automatic retrospective on Claude Code
// (Issue `#3323`). Same rule as is_claude_code_host in hooks/guard-zsh-glob.sh.
function isCodexInput(input) {
  const cw = input.context_window;
  const claudeCode = cw !== null && typeof cw === "object" && !Array.isArray(cw) && !("turn_id" in input);
  return typeof input.model === "string" && input.model !== "" && !claudeCode;
}

const CAP_STAGES = [512 * 1024, 8 * 1024 * 1024];

// `gh pr merge` at a command position. The leading set is what separates an
// invocation from the same three words sitting inside someone's grep pattern or
// echo string — `grep -n 'gh pr merge' file` puts a quote in front of `gh`, and
// a quote is not a command separator. Optional leading `VAR=value` assignments
// and an explicit path (`/usr/local/bin/gh`) are still invocations.
//
// Three shapes were missing until Issue `#1635` measured them, all of them
// false negatives (the direction this module calls expensive):
//   - command substitution and grouping — `` `gh pr merge` `` and `{ gh pr
//     merge; }` put a backtick or a brace in command position, not a quote
//   - reserved words that introduce a command on the same line — `if gh pr
//     merge …; then`, `else gh pr merge`, and `! gh pr merge`. `!` belongs
//     here rather than in the character class because POSIX requires it to be
//     its own word; `!gh` is history expansion, not a command. `else` is the
//     same class as `if`/`elif`/`then`/`do`: it introduces a command, and a
//     missing match is a silent drop. `)` (case-arm) is not in the leading
//     set; adding it would be the same accepted quote-internal false-positive
//     class as `;`, but it is not a reserved word and is left as a known
//     boundary rather than widening the character class.
//   - a newline directly after `merge`, so that `gh pr merge\necho done` is an
//     invocation. The tail stays a narrow allow-list rather than a negative
//     lookahead: `(?![A-Za-z0-9_-])` would also accept the `|` in the
//     argument-less form `sed 's|gh pr merge|x|'`. An argument-bearing
//     `s|gh pr merge 1|x|` still matches either tail, because the character
//     after `merge` is a space. The narrow tail therefore buys only the
//     argument-less sed delimiter, not "every docs edit in this repository".
const GH_PR_MERGE = /(?:^|[\n;&|(`{])[ \t]*(?:(?:!|if|elif|else|while|until|then|do|time)[ \t]+)*(?:[A-Za-z_][A-Za-z0-9_]*=[^\s]*[ \t]+)*(?:[^\s]*\/)?gh[ \t]+pr[ \t]+merge(?:[ \t\n]|$)/;

// Skill names are matched on the segment after the plugin prefix, so
// `ff-dev-toolkit:ace-curate` and a bare `ace-curate` both count, and a skill
// that merely contains the word (`ace-curate-report`) does not.
const TAIL_SKILLS = new Set(["ace-curate", "merge-cleanup"]);
// The user pointing at the chain tail themselves, including the explicit
// `/retrospective` of AC4. This has to match the command FORM, not the token
// anywhere in the text: a slash is also a path separator, so an earlier version
// that searched the whole prompt read `hooks/retrospective-stop.sh を直して` and
// `tests/retrospective-contract/verify.sh が落ちる` as chain tails — ordinary
// prompts in this repository, and the same noise class this module exists to
// remove. A notice carrying `/tmp/…/retrospective-review.log` defeated the
// notification narrowing the same way.
//
// The host records a typed slash command as `<command-name>/name</command-name>`
// (measured 2026-09-14, claude 2.1.x on macOS, across six local transcripts;
// those entries carry no `isMeta`, so they reach here as ordinary boundaries).
// A host that does not wrap it leaves the command as the prompt's first token.
const COMMAND_NAME = /<command-name>\s*([^<\s]+)\s*<\/command-name>/;
const TAIL_COMMAND = /^\/(?:[A-Za-z0-9_-]+:)?(?:ace-curate|merge-cleanup|retrospective)$/;

const invokesTailCommand = (text) => {
  if (typeof text !== "string") return false;
  const wrapped = COMMAND_NAME.exec(text);
  if (wrapped) return TAIL_COMMAND.test(wrapped[1]);
  return TAIL_COMMAND.test(text.trim().split(/\s+/)[0] || "");
};

// "A retrospective was delivered", not "the word appeared". Within a
// transcript span, only the heading form (`RETROSPECTIVE_DELIVERED`) and the
// strict one-line completion reports (`EXACT_COMPLETION_LINE`) mark a turn as
// done across all hosts, while the strict deferral line (`EXACT_DEFERRAL_LINE`)
// is honored only inside the latest Antigravity wake-up wave (before a
// SYSTEM_MESSAGE / system USER_INPUT boundary). A generic `振り返り:` prefix
// (`RETROSPECTIVE_DONE`) stays reserved for `last_assistant_message` so prose
// quoting the prefix inside the transcript never suppresses a real chain tail.
const RETROSPECTIVE_DELIVERED = /(^|\n)## セッション振り返り/;
const RETROSPECTIVE_DONE = /(^|\n)(振り返り:|## セッション振り返り)/m;
// Official one-line completion reports from skills/retrospective/SKILL.md
// (`振り返り: 改善候補なし`) and skills/retrospective/references/filing.md
// (`振り返り: 観測記録 OBS-NNN (...). 改善候補なし`). Evaluated after
// stripping fenced code blocks and anchored to line start + line end.
const EXACT_COMPLETION_LINE =
  /(?:^|\n)振り返り:[ \t]*(?:観測記録[ \t]+OBS-[0-9]+[^\r\n]*?[。.][ \t]*)?改善候補なし(?:[ \t]*(?:（[^\r\n）]*）|\([^\r\n)]*\)))?[。.]?[ \t]*(?=$|\r?\n)/;
// Official one-line deferral report requested by retrospective-stop.sh when
// work is still in progress. Honored only inside the latest Antigravity
// wake-up wave so a prior deferral never silences a retrospective after a
// wake-up completes work, and Claude Code transcripts keep their span behavior.
const EXACT_DEFERRAL_LINE =
  /(?:^|\n)振り返り:[ \t]*今回は作業完了前のため対象外(?:[ \t]*(?:（[^\r\n）]*）|\([^\r\n)]*\)))?[。.]?[ \t]*(?=$|\r?\n)/;
// Host-generated headers on Antigravity GENERIC steps proving an async wait
// actually started (rather than failed on launch):
//   - background task (`schedule`, background `run_command` / `run_workflow`):
//     line 1 `Created At:` + line 2 `Tool is running as a background task with task id: `
//   - newly created subagent (`invoke_subagent`):
//     one or more `Created At:` / `Completed At:` header pairs followed directly
//     by `Created the following subagent:\n{`
// Anchoring to these host headers prevents arbitrary command stdout (which
// follows `Command exited with code N.\n\nCommand output:`) or failed launches
// (`status: "ERROR"`) from suppressing a retrospective.
const ANTIGRAVITY_BG_TASK_GENERIC =
  /^Created At: [^\r\n]+\r?\nTool is running as a background task with task id: /;
const ANTIGRAVITY_SUBAGENT_CREATED_GENERIC =
  /^(?:Created At: [^\r\n]+\r?\nCompleted At: [^\r\n]+\r?\n)+Created the following subagent:\r?\n\{/;

const finish = (state) => {
  process.stdout.write(state);
  process.exit(0);
};

const skillSegment = (name) => {
  const trimmed = String(name).trim();
  const colon = trimmed.lastIndexOf(":");
  return colon === -1 ? trimmed : trimmed.slice(colon + 1);
};

const isChainTailTool = (block) => {
  if (!block || block.type !== "tool_use" || !block.input || typeof block.input !== "object") return false;
  const input = block.input;
  if (block.name === "Skill" && typeof input.skill === "string") {
    return TAIL_SKILLS.has(skillSegment(input.skill));
  }
  if (block.name === "SlashCommand" && typeof input.command === "string") {
    return invokesTailCommand(input.command);
  }
  if (block.name === "Bash" && typeof input.command === "string") {
    return GH_PR_MERGE.test(input.command);
  }
  return false;
};

// The boundary of "this turn" is the newest entry the host wrote for a prompt
// submission: type user, textual content, not a subagent's sidechain, not a
// tool result (those are user entries whose content is an array of
// tool_result blocks), not host bookkeeping (isMeta).
const boundaryText = (entry) => {
  if (!entry || entry.type !== "user" || entry.isSidechain === true || entry.isMeta === true) return null;
  const content = entry.message && entry.message.content;
  if (typeof content === "string") return content;
  if (!Array.isArray(content)) return null;
  if (content.some((block) => block && block.type === "tool_result")) return null;
  const text = content
    .filter((block) => block && block.type === "text" && typeof block.text === "string")
    .map((block) => block.text)
    .join("\n");
  return text === "" ? null : text;
};

// `isSidechain` is filtered for boundaries but NOT for evidence, and that
// asymmetry is the point: a subagent's prompt is not a turn boundary (nobody
// typed it), while a subagent's tool_use IS work this turn did — a merge or a
// cleanup delegated to a background agent still reached the chain tail. Making
// this symmetric would drop delegated tails on hosts that inline subagent
// entries, which is the false-negative direction.
const assistantBlocks = (entry) => {
  if (!entry || entry.type !== "assistant") return [];
  const content = entry.message && entry.message.content;
  return Array.isArray(content) ? content : [];
};

// A retrospective already delivered inside this same turn span. A background
// task finishing re-enters the agent, and whether that re-entry writes a user
// entry — a turn boundary — depends on the notice: measured 2026-09-15 by
// correlating task ids across four local transcripts, most re-entries wrote a
// `type:"user"` record, while 3 to 5 per session appeared only as `attachment`
// records and left no boundary at all. A span can therefore hold the chain
// tail, the retrospective, and then several more responses, and without this
// terminal state the fallback re-asks on every one of them — the noise OBS-187
// is about, moved later in the session. last_assistant_message only carries the
// newest response, so the answer has to come from the transcript.
// Strip CommonMark fenced code blocks (``` or ~~~ of length >= 3, up to 3
// leading spaces) so documentation examples inside code blocks are never
// mistaken for an actual retrospective status line. An unclosed fence masks
// through end-of-text (fail-closed toward not suppressing a tail).
const stripFencedCodeBlocks = (text) => {
  const lines = text.split(/\r?\n/);
  const kept = [];
  let fenceChar = "";
  let fenceLen = 0;
  for (const line of lines) {
    if (fenceChar === "") {
      const open = /^[ ]{0,3}(`{3,}|~{3,})(.*)$/.exec(line);
      if (open && !(open[1][0] === "`" && open[2].includes("`"))) {
        fenceChar = open[1][0];
        fenceLen = open[1].length;
        kept.push("");
        continue;
      }
      kept.push(line);
    } else {
      const close = /^[ ]{0,3}(`{3,}|~{3,})[ \t]*$/.exec(line);
      if (close && close[1][0] === fenceChar && close[1].length >= fenceLen) {
        fenceChar = "";
        fenceLen = 0;
      }
      kept.push("");
    }
  }
  return kept.join("\n");
};

const deliveredRetrospective = (block) =>
  block && block.type === "text" && typeof block.text === "string" && RETROSPECTIVE_DELIVERED.test(block.text);

const reportedRetrospectiveCompletion = (block) =>
  block &&
  block.type === "text" &&
  typeof block.text === "string" &&
  EXACT_COMPLETION_LINE.test(stripFencedCodeBlocks(block.text));

const reportedRetrospectiveDeferral = (block) =>
  block &&
  block.type === "text" &&
  typeof block.text === "string" &&
  EXACT_DEFERRAL_LINE.test(stripFencedCodeBlocks(block.text));

const isAntigravityEntry = (rawEntry) =>
  Boolean(
    rawEntry &&
      typeof rawEntry === "object" &&
      !rawEntry.message &&
      (rawEntry.type === "USER_INPUT" ||
        rawEntry.type === "PLANNER_RESPONSE" ||
        rawEntry.type === "GENERIC" ||
        rawEntry.type === "SYSTEM_MESSAGE" ||
        rawEntry.type === "CHECKPOINT" ||
        rawEntry.type === "ERROR_MESSAGE"),
  );

const isAntigravityAsyncWaitGeneric = (rawEntry) => {
  if (!rawEntry || typeof rawEntry !== "object" || rawEntry.message) return false;
  if (rawEntry.type !== "GENERIC" || rawEntry.status === "ERROR") return false;
  if (typeof rawEntry.content !== "string") return false;
  return (
    ANTIGRAVITY_BG_TASK_GENERIC.test(rawEntry.content) ||
    ANTIGRAVITY_SUBAGENT_CREATED_GENERIC.test(rawEntry.content)
  );
};

// Grok Build records. Normalized into the Claude `{type, message}` shape so
// boundaryText / assistantBlocks / isChainTailTool stay the only matchers.
// `null` means "this record is not a boundary and not evidence" (skip it).
const TAIL_SKILL_FILE = /(?:^|\/)skills\/(ace-curate|merge-cleanup|retrospective)\/SKILL\.md$/;

const parseToolArguments = (value) => {
  if (value && typeof value === "object") return value;
  if (typeof value !== "string" || value === "") return null;
  try {
    const parsed = JSON.parse(value);
    return parsed && typeof parsed === "object" ? parsed : null;
  } catch (_) {
    return null;
  }
};

const toolUseFromRaw = (name, raw, options) => {
  if (!raw || typeof raw !== "object") return null;
  const allowReadSkill = !options || options.allowReadSkill !== false;
  if ((name === "run_terminal_command" || name === "Bash") && typeof raw.command === "string") {
    return { type: "tool_use", name: "Bash", input: { command: raw.command } };
  }
  if (name === "run_command" && typeof raw.CommandLine === "string") {
    return { type: "tool_use", name: "Bash", input: { command: raw.CommandLine } };
  }
  if ((name === "Skill" || name === "skill") && typeof raw.skill === "string") {
    return { type: "tool_use", name: "Skill", input: { skill: raw.skill } };
  }
  if (name === "SlashCommand" && typeof raw.command === "string") {
    return { type: "tool_use", name: "SlashCommand", input: { command: raw.command } };
  }
  if (allowReadSkill && (name === "read_file" || name === "Read")) {
    const filePath = ["target_file", "file_path", "path", "Path"]
      .map((key) => raw[key])
      .find((value) => typeof value === "string");
    const segment = typeof filePath === "string" ? TAIL_SKILL_FILE.exec(filePath) : null;
    if (!segment) return null;
    // `/retrospective` is a tail command, not a TAIL_SKILLS member. Emit the
    // slash form so the existing command matcher sees it.
    if (segment[1] === "retrospective") {
      return { type: "tool_use", name: "SlashCommand", input: { command: "/retrospective" } };
    }
    return { type: "tool_use", name: "Skill", input: { skill: segment[1] } };
  }
  return null;
};

const grokChunkText = (update) => {
  const content = update.content;
  if (typeof content === "string") return content;
  if (content && typeof content === "object" && typeof content.text === "string") return content.text;
  return "";
};

const normalizeGrokUpdate = (update) => {
  const kind = update.sessionUpdate;
  if (kind === "user_message_chunk") {
    const text = grokChunkText(update);
    if (text === "") return null;
    return { type: "user", message: { content: text } };
  }
  if (kind === "agent_message_chunk") {
    const text = grokChunkText(update);
    if (text === "") return null;
    return { type: "assistant", message: { content: [{ type: "text", text }] } };
  }
  // tool_call_update carries file bodies and command output. Only the
  // invocation record is evidence.
  if (kind !== "tool_call") return null;
  const metaTool = update._meta && update._meta["x.ai/tool"];
  const name =
    (metaTool && typeof metaTool.name === "string" && metaTool.name) ||
    (typeof update.title === "string" ? update.title : "");
  const block = toolUseFromRaw(name, update.rawInput);
  if (!block) return null;
  return { type: "assistant", message: { content: [block] } };
};

const normalizeGrokChat = (entry) => {
  if (entry.type === "reasoning" || entry.type === "tool_result" || entry.type === "system") return null;
  if (entry.type === "user") {
    // compaction summaries and system reminders sit after the real prompt.
    // Treating the newest one as the boundary hides a tail behind it.
    if (typeof entry.synthetic_reason === "string" && entry.synthetic_reason !== "") return null;
    const content = entry.content;
    if (typeof content === "string" || Array.isArray(content)) {
      return { type: "user", message: { content } };
    }
    return null;
  }
  if (entry.type !== "assistant") return null;
  const blocks = [];
  if (typeof entry.content === "string" && entry.content !== "") {
    blocks.push({ type: "text", text: entry.content });
  }
  const calls = Array.isArray(entry.tool_calls) ? entry.tool_calls : [];
  for (const call of calls) {
    const raw = parseToolArguments(call && call.arguments);
    const name = call && typeof call.name === "string" ? call.name : "";
    const block = toolUseFromRaw(name, raw);
    if (block) blocks.push(block);
  }
  if (blocks.length === 0) return null;
  return { type: "assistant", message: { content: blocks } };
};

const findMatchedOpenTagStart = (text, tagName, closeIndex) => {
  const openToken = `<${tagName}>`;
  const closeToken = `</${tagName}>`;
  let depth = 1;
  let cursor = closeIndex;
  while (cursor > 0) {
    const prevOpen = text.lastIndexOf(openToken, cursor - 1);
    const prevClose = text.lastIndexOf(closeToken, cursor - 1);
    if (prevOpen < 0) return -1;
    if (prevClose > prevOpen) {
      depth += 1;
      cursor = prevClose;
    } else {
      depth -= 1;
      if (depth === 0) return prevOpen;
      cursor = prevOpen;
    }
  }
  return -1;
};

const extractAntigravityUserRequest = (content) => {
  const openMatch = /^\s*<USER_REQUEST>/.exec(content);
  if (!openMatch) return content;
  const rest = content.slice(openMatch[0].length);
  let work = rest.replace(/\s+$/, "");

  for (let steps = 0; steps < 16; steps += 1) {
    if (work.endsWith("</USER_REQUEST>")) {
      return work.slice(0, work.length - "</USER_REQUEST>".length);
    }
    const closeTagMatch = /<\/([A-Z][A-Z0-9_]{1,63})>$/.exec(work);
    if (!closeTagMatch) break;
    const tagName = closeTagMatch[1];
    if (tagName === "USER_REQUEST") break;
    const closeStart = work.length - closeTagMatch[0].length;
    const openStart = findMatchedOpenTagStart(work, tagName, closeStart);
    if (openStart < 0) break;
    const beforeTag = work.slice(0, openStart).replace(/\s+$/, "");
    if (!beforeTag.endsWith("</USER_REQUEST>") && !/<\/[A-Z][A-Z0-9_]{1,63}>$/.test(beforeTag)) {
      break;
    }
    work = beforeTag;
  }

  const metaIdx = rest.lastIndexOf("<ADDITIONAL_METADATA>");
  if (metaIdx >= 0 && rest.indexOf("</ADDITIONAL_METADATA>", metaIdx) < 0) {
    const beforeMeta = rest.slice(0, metaIdx).replace(/\s+$/, "");
    if (beforeMeta.endsWith("</USER_REQUEST>")) {
      return beforeMeta.slice(0, beforeMeta.length - "</USER_REQUEST>".length);
    }
  }

  const lastClose = rest.lastIndexOf("</USER_REQUEST>");
  if (lastClose >= 0) {
    return rest.slice(0, lastClose);
  }
  return rest;
};

// Compact Antigravity transcripts store string tool-call arguments JSON-encoded a
// second time (e.g. "\"gh pr merge 42\""). Unwrap single string literals only.
const unwrapJsonEncodedString = (value) => {
  if (typeof value !== "string" || !value.startsWith('"') || !value.endsWith('"')) {
    return value;
  }
  try {
    const parsed = JSON.parse(value);
    return typeof parsed === "string" ? parsed : value;
  } catch {
    return value;
  }
};

const normalizeAntigravityToolArgs = (raw) => {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return raw;
  const out = Object.create(null);
  for (const [key, val] of Object.entries(raw)) {
    out[key] = unwrapJsonEncodedString(val);
  }
  return out;
};

const normalizeAntigravityStep = (entry) => {
  if (
    entry.type === "GENERIC" ||
    entry.type === "SYSTEM_MESSAGE" ||
    entry.type === "CHECKPOINT" ||
    entry.type === "ERROR_MESSAGE"
  ) {
    return null;
  }
  if (entry.type === "USER_INPUT") {
    if (entry.source === "SYSTEM") return null;
    if (typeof entry.content !== "string") return null;
    const text = extractAntigravityUserRequest(entry.content);
    if (text.trim() === "") return null;
    return { type: "user", message: { content: text } };
  }
  if (entry.type !== "PLANNER_RESPONSE") return null;
  const blocks = [];
  if (typeof entry.content === "string" && entry.content !== "") {
    blocks.push({ type: "text", text: entry.content });
  }
  const calls = Array.isArray(entry.tool_calls) ? entry.tool_calls : [];
  for (const call of calls) {
    const raw = normalizeAntigravityToolArgs(
      parseToolArguments(call && (call.args !== undefined && call.args !== null ? call.args : call.arguments)),
    );
    const name = call && typeof call.name === "string" ? call.name : "";
    // Do not map Antigravity read_file(SKILL.md) to Skill execution: sessions often
    // inspect tail skill files in transcript_full.jsonl without running them.
    const block = toolUseFromRaw(name, raw, { allowReadSkill: false });
    if (block) blocks.push(block);
  }
  if (blocks.length === 0) return null;
  return { type: "assistant", message: { content: blocks } };
};

const normalizeRecord = (entry) => {
  if (!entry || typeof entry !== "object") return entry;
  // Claude JSONL. Presence of `message` is the discriminator, not absence of
  // some other field.
  if (entry.message) return entry;
  const update = entry.params && entry.params.update;
  if (update && typeof update === "object" && typeof update.sessionUpdate === "string") {
    return normalizeGrokUpdate(update);
  }
  if (
    entry.type === "USER_INPUT" ||
    entry.type === "PLANNER_RESPONSE" ||
    entry.type === "GENERIC" ||
    entry.type === "SYSTEM_MESSAGE" ||
    entry.type === "CHECKPOINT" ||
    entry.type === "ERROR_MESSAGE"
  ) {
    return normalizeAntigravityStep(entry);
  }
  if (
    entry.type === "user" ||
    entry.type === "assistant" ||
    entry.type === "reasoning" ||
    entry.type === "tool_result" ||
    entry.type === "system"
  ) {
    return normalizeGrokChat(entry);
  }
  return entry;
};

// Newest-first already stops on the newer user chunk. Pull in adjacent older
// user chunks only to recover a tail command that the newer fragment hides.
// A prefix snapshot keeps the newer text. A tool call, a blank line, or an
// unreadable line ends the run, so an older turn cannot leak into this one.
// Names accepted by TAIL_COMMAND. A fragment is kept only while the joined
// token is still a prefix of one of these. Growing past all of them
// (`/retrospective-stop.sh`) stops the accumulation.
const TAIL_COMMAND_NAMES = ["ace-curate", "merge-cleanup", "retrospective"];

const isTailCommandPrefix = (text) => {
  if (typeof text !== "string") return false;
  const token = text.trim().split(/\s+/)[0] || "";
  if (token === "/") return true;
  if (!token.startsWith("/")) return false;
  const body = token.slice(1);
  const colon = body.lastIndexOf(":");
  const name = colon === -1 ? body : body.slice(colon + 1);
  if (name === "") return false;
  if (colon !== -1 && !/^[A-Za-z0-9_-]+:$/.test(body.slice(0, colon + 1))) return false;
  return TAIL_COMMAND_NAMES.some((cmd) => cmd.startsWith(name));
};

const mergeUserChunk = (older, newer) => {
  if (newer.startsWith(older)) return newer;
  if (invokesTailCommand(newer)) return newer;
  const joined = older + newer;
  if (invokesTailCommand(joined) || isTailCommandPrefix(joined)) return joined;
  return newer;
};

const coalesceUserPrompt = (lines, index, newest) => {
  const older = [];
  for (let j = index - 1; j >= 0; j -= 1) {
    const line = lines[j];
    if (!line) break;
    let parsed;
    try {
      parsed = JSON.parse(line);
    } catch (_) {
      break;
    }
    const normalized = normalizeRecord(parsed);
    if (normalized === null) break;
    const text = boundaryText(normalized);
    if (text === null) break;
    older.push(text);
  }
  if (older.length === 0) return newest;
  let acc = older[older.length - 1];
  for (let k = older.length - 2; k >= 0; k -= 1) {
    acc = mergeUserChunk(acc, older[k]);
  }
  return mergeUserChunk(acc, newest);
};

// Scan one tail slice newest-first. Returns "tail", "done", "no-tail",
// "unknown" (a record that cannot be read, so nothing further can be claimed),
// or null when the slice ran out before the turn boundary appeared (the caller
// then widens it).
const scanSlice = (text, partialHead) => {
  const lines = text.split("\n");
  // Track whether the newest-first walk is still inside the latest Antigravity
  // wake-up wave (before any SYSTEM_MESSAGE / system USER_INPUT boundary). Only
  // async launches or a backgrounded tool GENERIC in this latest wave indicate
  // an in-progress async wait; older waves before a wake-up SYSTEM_MESSAGE are
  // ignored so final completion turns still reach prior chain-tail commands.
  let inLatestAntigravityWave = true;
  for (let i = lines.length - 1; i >= 0; i -= 1) {
    const line = lines[i];
    if (!line) continue;
    // No content pre-filter here. An earlier version skipped lines holding
    // neither `"tool_use"` nor `"user"` — which silently skipped assistant
    // text-only entries, the very records that carry a delivered retrospective,
    // and a skipped record reads exactly like an absent one (a false negative,
    // the expensive direction). It bought little anyway: the big lines are tool
    // results, and those are `"type":"user"` records that the filter let
    // through regardless. Measured 2026-09-14 on a 23 MB transcript: ~50 ms
    // either way. The budget to compare against is not the hook's whole 5 s —
    // retrospective-stop.sh allocates up to ~4.3 s of that to the stdin read
    // and drain, so the residual for this scan is about 1 s.
    let entry;
    try {
      entry = JSON.parse(line);
    } catch (_) {
      // Only line 0 of a slice that starts mid-file is explained: the tail read
      // cut it. Anywhere else — a record still being flushed at Stop time, a
      // corrupt write — the honest answer is that the decisive evidence might
      // have been in THIS line, so nothing can be concluded from the older
      // lines behind it. Skipping it would silently convert "could not read the
      // record" into "there is provably no tail", which is the false negative
      // this module is built to avoid.
      if (i === 0 && partialHead) continue;
      return "unknown";
    }
    const isAntigravity = isAntigravityEntry(entry);
    if (isAntigravity) {
      if (entry.type === "SYSTEM_MESSAGE" || (entry.type === "USER_INPUT" && entry.source === "SYSTEM")) {
        inLatestAntigravityWave = false;
      } else if (inLatestAntigravityWave && isAntigravityAsyncWaitGeneric(entry)) {
        return "no-tail";
      }
    }
    const normalized = normalizeRecord(entry);
    if (normalized === null) continue;
    entry = normalized;
    // Entries are walked newest-first; within one entry, POSITION decides.
    // An ordinary assistant message is `[text][tool_use]`, so a retrospective
    // followed by a chain-tail tool_use means the tail is still owed, while a
    // tail followed by a retrospective means it was already paid.
    //
    // Returning the FIRST match instead inverted both directions (measured
    // 2026-09-15, Issue `#1635`). The expensive half was the Epic batch shape
    // `[振り返り][tool_use]` — an agent delivering one PR's retrospective and
    // moving straight to the next PR's `/merge-cleanup` in the same message —
    // which read as "done" and silently dropped a retrospective that was owed.
    // The comment here used to justify that as "not a case the skill's own
    // output produces", but what produces it is the agent's response, not the
    // skill. The other half blocked turns that had already delivered one.
    //
    // A tie is impossible: one block cannot be both a text block and a
    // tool_use. `-1` for absent therefore also gives the single-kind answers —
    // a tail alone beats -1, a retrospective alone does not.
    const blocks = assistantBlocks(entry);
    let lastRetrospective = -1;
    let lastTail = -1;
    for (let b = 0; b < blocks.length; b += 1) {
      if (deliveredRetrospective(blocks[b])) lastRetrospective = b;
      if (reportedRetrospectiveCompletion(blocks[b])) lastRetrospective = b;
      if (isAntigravity && inLatestAntigravityWave && reportedRetrospectiveDeferral(blocks[b])) {
        lastRetrospective = b;
      }
      if (isChainTailTool(blocks[b])) lastTail = b;
    }
    if (lastRetrospective !== -1 || lastTail !== -1) {
      return lastTail > lastRetrospective ? "tail" : "done";
    }
    let prompt = boundaryText(entry);
    if (prompt !== null) {
      prompt = coalesceUserPrompt(lines, i, prompt);
      return invokesTailCommand(prompt) ? "tail" : "no-tail";
    }
  }
  return null;
};

// readSync is allowed to come back short, and a short read here would not just
// lose data — it would hand back the OLDEST part of the slice while the scan
// below assumes it is holding the newest. Loop until the window is full.
const readTail = (fd, size, bytes) => {
  const length = Math.min(size, bytes);
  const buffer = Buffer.allocUnsafe(length);
  let filled = 0;
  while (filled < length) {
    const read = fs.readSync(fd, buffer, filled, length - filled, size - length + filled);
    // A short read that ends early leaves the NEWEST bytes missing, because the
    // window is filled from `size - length` upward. Returning it would hand the
    // scan the wrong end of the file while it assumes it holds the newest — so
    // an incomplete window is not a smaller window, it is no answer at all.
    if (read <= 0) return null;
    filled += read;
  }
  return buffer.toString("utf8", 0, filled);
};

const reachedChainTail = (transcriptPath) => {
  if (typeof transcriptPath !== "string" || transcriptPath === "") return "first";
  let fd;
  try {
    fd = fs.openSync(transcriptPath, "r");
  } catch (_) {
    return "first";
  }
  try {
    const size = fs.fstatSync(fd).size;
    if (size === 0) return "first";
    let verdict = null;
    for (const bytes of CAP_STAGES) {
      const slice = readTail(fd, size, bytes);
      if (slice === null) return "first";
      verdict = scanSlice(slice, bytes < size);
      // A slice that already covers the whole file cannot grow, and a decided
      // slice does not need to. "unknown" does not grow out of it either — the
      // unreadable record is in every wider window too.
      if (verdict !== null || bytes >= size) break;
    }
    if (verdict === "no-tail") return "no-tail";
    if (verdict === "done") return "active";
    // "tail", "unknown" and an undecided scan all block; only the reason differs.
    return "first";
  } catch (_) {
    return "first";
  } finally {
    try {
      fs.closeSync(fd);
    } catch (_) {
      /* the fd is going away with the process anyway */
    }
  }
};

const MAX_STDIN_BYTES = 16 * 1024 * 1024;
const stdinChunks = [];
let stdinBytes = 0;
let stdinExceeded = false;
process.stdin.on("data", (chunk) => {
  if (stdinExceeded) return;
  const buf = Buffer.isBuffer(chunk) ? chunk : Buffer.from(String(chunk), "utf8");
  stdinBytes += buf.length;
  if (stdinBytes > MAX_STDIN_BYTES) {
    stdinExceeded = true;
    stdinChunks.length = 0;
    const drainTimer = setTimeout(() => process.exit(2), 3000);
    drainTimer.unref();
    return;
  }
  stdinChunks.push(buf);
});
process.stdin.on("end", () => {
  if (stdinExceeded) process.exit(2);
  const source = Buffer.concat(stdinChunks, stdinBytes).toString("utf8");
  let input;
  try {
    input = JSON.parse(source);
  } catch (_) {
    process.exit(2);
  }
  // `null` and scalars parse fine but are not Stop inputs; without this the
  // property read below throws and the process exits 1, which the caller cannot
  // tell from a module that will not run at all.
  if (!input || typeof input !== "object") process.exit(2);
  if (input.hook_event_name !== "Stop") process.exit(2);
  if (typeof input.stop_hook_active !== "boolean") process.exit(2);
  const message = typeof input.last_assistant_message === "string" ? input.last_assistant_message : "";
  // Codex renders a Stop decision:block reason as a visible HookPrompt, so that
  // host relies on the UserPromptSubmit pre-injection alone.
  const codexStop = isCodexInput(input);
  if (input.stop_hook_active || RETROSPECTIVE_DONE.test(message) || codexStop) finish("active");
  finish(reachedChainTail(input.transcript_path));
});
