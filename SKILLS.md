# SKILLS.md — Project Skill Routing Map

This file maps each phase of **Travel** to the installed agent skills in `C:\Users\Adi\.gemini\config\skills\`. Load a skill's `SKILL.md` only when working in that phase.

| Phase / Task | Skill(s) to Load | Purpose |
|---|---|---|
| **1. Requirements & Open Decisions** | `grilling`, `grill-with-docs`, `domain-modeling`, `to-spec` | Stress-test scope, resolve `D1`–`D4` in `DECISION.md`, maintain canonical glossary without implementation leakage. |
| **2. Research & Prior Art** | `agent-reach`, `research` | Gather Reddit/platform feedback and primary-source pricing/policy facts (read-only). |
| **3. Architecture & Seams** | `codebase-design`, `state-machine`, `ieee-writing` | Keep modules deep behind small interfaces (`StorageAdapter`, `UploadEngine`, `MediaCache`), model upload/invite state transitions cleanly, structure technical docs. |
| **4. Implementation Discipline** | `ponytail`, `tdd`, `to-tickets` | Build the smallest complete change that works; slice features into tracer-bullet tickets with red-green tests on critical logic (upload queue, dedupe, RLS, invite acceptance). |
| **5. UI, Motion & Accessibility** | `upscale-the-design`, `better-layout`, `better-colors`, `better-typography`, `better-motion`, `better-accessibility`, `ios-hig-design` | Keep folder covers editorial (not a Drive clone), enforce 44×44 pt tap targets, tabular numerals, contrast ≥ 4.5:1, smooth hero transitions, reduced-motion respect. |
| **6. Debugging & Review** | `diagnosing-bugs`, `code-review`, `ponytail-review` | Reproduce failures with a tight feedback loop before patching; review diffs against `REQUIREMENTS.md` and `AGENTS.md`. |
| **7. Security / Compliance Check** | `firebase-security-rules-auditor` *(reference checklist only — project uses Postgres RLS)* | Double-check authorization gaps, IDOR, ownership checks, and size limits when auditing Edge Functions and RLS policies. |

## Standing Rules for Skill Usage
- Prefer built-in web search before `agent-reach` browser channels for public pages.
- Do **not** pull in skills unrelated to the active phase.
- Never silently add dependencies, abstractions, or features marked out-of-scope in `DECISION.md` (`ADR-008`).
