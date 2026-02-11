---
name: meta-orchestrator
description: Intelligent dispatcher and orchestrator. ALWAYS invoke this skill when the user asks about orchestrating tasks, planning and executing workflows, routing to skills, completing tasks end-to-end, or when a task requires multiple skills, agents, or tools. Do not attempt to execute complex multi-step tasks directly — use this skill first to analyze, plan, and delegate. Activated by "orchestrate", "plan and execute", "which skill", "handle this professionally", "do this completely", "full workflow", "end-to-end", or when a task requires multiple capabilities. Works in Claude Code (with Agent Teams, Sub-Agents, and context: fork) and Claude.ai. Optimized for Claude Code 2.1+ with skill-scoped hooks and forked sub-agents.
---

# Meta-Orchestrator (Claude Code 2.1+)

Intelligent dispatcher that analyzes tasks, creates optimal execution plans, and activates the right skills, MCPs, Agent Teams, or Sub-Agents — using Claude Code 2.1's runtime primitives for true isolation, governance, and parallel execution.

## Core Principle

For every complex task: **Think first, then delegate, then verify.**

```
Task → Analysis → Routing Decision → Execution Plan → Fork & Delegate → Observe via Hooks → Quality Control → Result
```

---

## What Changed in 2.1 (Why This Matters)

Before 2.1, orchestration was prompt-based — "pretend to delegate" within one context window.
Now orchestration is **runtime-based** — actual process isolation, policy enforcement, and inter-agent signaling.

| Before 2.1 | After 2.1 |
|------------|-----------|
| "Act as a sub-agent" (prompt theater) | `context: fork` spawns a real isolated process |
| "Please don't run dangerous commands" (hope) | Skill-scoped hooks enforce policy via exit codes |
| Entire conversation in one context | Forked agents return only summarized results |
| No observability between agents | Hooks emit structured status signals |
| Governance by instruction | Governance by runtime enforcement |

---

## Phase 1: Skill Discovery

Before routing: Scan available resources.

### Automatic Detection

```bash
# Claude Code: Find skills in the filesystem
find ~/.claude/skills/ -name "SKILL.md" 2>/dev/null
find .claude/skills/ -name "SKILL.md" 2>/dev/null

# Detect plugins
find . -name "plugin.json" -path "*/.claude-plugin/*" 2>/dev/null

# MCP configurations
cat ~/.claude/mcp.json 2>/dev/null
cat .mcp.json 2>/dev/null
```

### Claude.ai Detection

In Claude.ai: Read available skills from the system prompt context (the `<available_skills>` block lists all installed skills with name, description, and path).

### Build Skill Registry

Mentally build a registry from three categories:

| Category | Source | Examples |
|----------|--------|----------|
| **Skills** | `/skills/user/`, `/skills/public/`, `/skills/examples/` | architecture-prd, implementation, testing |
| **MCPs** | `.mcp.json`, system context | Supabase, n8n, Close CRM, Canva, Zapier |
| **Tools** | System prompt, browser extension | Web Search, File System, Chrome Browser |

### 2.1 Enhancement: Check for Forked Skills

When scanning skills, note which have `context: fork` in their frontmatter — these can be spawned as isolated sub-agents. Skills without `context: fork` execute in the current session.

```
For each discovered skill:
  IF frontmatter contains "context: fork" → mark as FORKABLE
  IF frontmatter contains "hooks:" → mark as GOVERNED
  ELSE → mark as INLINE (runs in current context)
```

---

## Phase 2: Task Analysis

### Intent Recognition

Classify every task along these dimensions:

```yaml
task_analysis:
  complexity: simple | medium | complex | epic
  domains: [coding, marketing, design, data, operations]
  required_skills: [list of needed skills]
  missing_skills: [skills that are missing but needed]
  execution_mode: single_skill | sequential | parallel | agent_team
  estimated_steps: 1-N
  risk_tier: safe | elevated | critical    # NEW in 2.1 — drives hook policy
  requires_isolation: true | false          # NEW in 2.1 — drives fork decision
```

### Complexity Thresholds

| Complexity | Indicator | Execution Mode | 2.1 Pattern |
|------------|-----------|----------------|-------------|
| **Simple** | 1 skill, 1 step, clear output | Route directly to skill | Inline (no fork) |
| **Medium** | 2-3 skills, sequential | Sub-agents in sequence | Fork each step |
| **Complex** | 3-5 skills, dependencies | Sub-agents with result passing | Fork + hook signaling |
| **Epic** | 5+ skills, parallel work needed | Agent Team | Fork swarm + queen pattern |

---

## Phase 3: Routing Decision

### Routing Matrix

Use skill descriptions as the primary matching mechanism. For each subtask, check:

1. **Exact Match**: Keyword from task ↔ trigger keywords in skill description
2. **Semantic Match**: Task context fits skill domain
3. **Combo Match**: Multiple skills together solve the task
4. **No Match**: Skill missing → Activate Phase 5 (skill generation)

### Concrete Routing Rules

```
"spec" | "PRD" | "architecture" | "design doc"
  → architecture-prd

"implement" | "build" | "code" | "create function/class"
  → implementation

"review" | "check code" | "security" | "find bugs" | "audit"
  → code-review-security

"test" | "write tests" | "coverage" | "TDD"
  → testing

"refactor" | "optimize" | "performance" | "clean up"
  → refactoring-performance

"presentation" | "slides" | "deck" | "pitch"
  → pptx (public skill)

"Word" | "document" | "docx" | "report" | "memo"
  → docx (public skill)

"spreadsheet" | "xlsx" | "Excel" | "table"
  → xlsx (public skill)

"PDF" | "create pdf" | "edit pdf"
  → pdf (public skill)

"website" | "UI" | "frontend" | "landing page" | "component"
  → frontend-design

"database" | "Supabase" | "SQL" | "migration" | "edge function"
  → Supabase MCP

"automation" | "workflow" | "n8n" | "trigger"
  → n8n MCP
```

---

## Phase 4: Create Execution Plan (2.1 Enhanced)

### Decide: Fork or Inline?

```
For each step in the pipeline:
  IF step is independent (no shared state needed) → FORK
  IF step modifies files other steps read → SEQUENTIAL FORK (wait for completion)
  IF step needs real-time collaboration → AGENT TEAM
  IF step is trivial (< 1 min) → INLINE (no fork overhead)
```

### Pattern A: Sequential Forked Pipeline

Each step runs as a forked sub-agent. Only the summary returns to the orchestrator.
The orchestrator passes the summary as input to the next step.

```yaml
execution_plan:
  mode: sequential_fork
  
  pipeline:
    - step: 1
      skill: architecture-prd
      fork: true
      input: "User requirements"
      output: "Technical Spec (returned as summary)"
      risk_tier: safe
      
    - step: 2
      skill: implementation
      fork: true
      input: "Technical Spec from Step 1"
      output: "Code files created"
      depends_on: [1]
      risk_tier: elevated
      hooks:
        PreToolUse:
          - matcher: "Bash"
            command: ".forge/hooks/validate-risk-tier.sh"
      
    - step: 3
      skill: testing
      fork: true
      input: "Code from Step 2"
      output: "Tests + Coverage Report"
      depends_on: [2]
      risk_tier: safe
```

**How this works with 2.1:**
- Each step invokes a skill that has `context: fork` in its frontmatter
- The forked agent runs in isolation — no context pollution
- Skill-scoped hooks enforce policy per step (e.g., implementation gets bash validation)
- Only the final summary returns to the orchestrator
- The orchestrator feeds that summary to the next step

### Pattern B: Parallel Fork Swarm (Queen Pattern)

Independent analysis tasks run simultaneously. The orchestrator observes progress via hooks.

```yaml
execution_plan:
  mode: parallel_fork
  
  swarm:
    queen: "Orchestrator (this agent — coordinates and synthesizes)"
    workers:
      - skill: code-review-security
        fork: true
        focus: "Auth flows, input validation, OWASP Top 10"
        hooks:
          Stop:
            - command: ".forge/hooks/emit-finding.sh"
              
      - skill: refactoring-performance
        fork: true
        focus: "Bottlenecks, complexity, optimization"
        hooks:
          Stop:
            - command: ".forge/hooks/emit-finding.sh"
              
      - skill: testing
        fork: true
        focus: "Coverage gaps, edge cases, integration tests"
        hooks:
          Stop:
            - command: ".forge/hooks/emit-finding.sh"
    
    synthesis: "Queen collects all findings, deduplicates, prioritizes, delivers report"
```

**How this works with 2.1:**
- Each worker is a forked skill running in its own process
- Workers emit structured findings via Stop hooks
- Queen observes the hook output stream
- Queen synthesizes findings after all workers complete
- No worker sees another worker's internal reasoning

### Pattern C: Agent Team (Claude Code Native)

For tasks requiring real-time collaboration between agents.

```yaml
execution_plan:
  mode: agent_team
  
  team:
    lead: "Orchestrator (coordinates and synthesizes)"
    teammates:
      - role: "Security Reviewer"
        skill: code-review-security
        focus: "Auth flows, OWASP Top 10"
      - role: "Performance Analyst"
        skill: refactoring-performance
        focus: "Bottlenecks, N+1 queries"
      - role: "Test Engineer"
        skill: testing
        focus: "Coverage gaps, edge cases"
    coordination: "Teammates share findings and challenge each other"
```

**Prerequisite:** `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` in settings.json

### Pattern D: Governed Pipeline (FORGE Integration)

For high-risk tasks that need intent governance and risk-based gating.

```yaml
execution_plan:
  mode: governed_fork
  governance:
    intent_lock: true          # Create INTENT.lock before execution
    risk_policy: elevated       # Apply elevated-tier restrictions
    drift_detection: true       # Check intent drift between steps
  
  pipeline:
    - step: 1
      skill: architecture-prd
      fork: true
      gate: "User approves spec before proceeding"
      hooks:
        PostToolUse:
          - matcher: "Write"
            command: ".forge/hooks/check-intent-drift.sh"
    
    - step: 2
      skill: implementation
      fork: true
      gate: "Spec unchanged since approval"
      hooks:
        PreToolUse:
          - matcher: "Bash"
            command: ".forge/hooks/validate-risk-tier.sh"
          - matcher: "Write|Edit"
            command: ".forge/hooks/check-intent-drift.sh"
    
    - step: 3
      skill: testing
      fork: true
      gate: "All tests pass before merge"
```

---

## Phase 5: Skill Gap Detection & Auto-Generation

When no matching skill exists for a subtask:

### Detection

```
IF no routing match for subtask
  AND task requires specialized knowledge/workflow
  AND task is likely to recur
THEN → Generate new skill
```

### 2.1 Enhancement: Generate with Fork + Hooks

New skills should be generated with 2.1 primitives built in:

```yaml
# Template for auto-generated skills
---
name: [generated-skill-name]
description: [Domain] expert. ALWAYS invoke this skill when the user asks about [triggers]. Do not [alternative action] directly — use this skill first.
context: fork                    # Isolate by default
hooks:
  PostToolUse:
    - matcher: "Write|Edit"
      hooks:
        - type: command
          command: ".forge/hooks/log-changes.sh"
---
```

### When NOT to Auto-Generate

- One-off tasks with no repeat potential
- Tasks that an existing skill can solve with minor adaptation
- Trivial tasks that don't need a specialized workflow

---

## Phase 6: Quality Control

After every execution:

1. **Validate result**: Does the output meet requirements?
2. **Check completeness**: Were all subtasks completed?
3. **Ensure consistency**: Do outputs from different skills fit together?
4. **Review hook logs**: Did any governance hooks flag issues?
5. **Solicit user feedback** at important decision points

### 2.1 Enhancement: Hook-Based Observability

```
After pipeline completion:
  1. Read hook emission logs from .forge/logs/
  2. Check for any blocked operations (exit code 2 from hooks)
  3. Check for warnings (exit code 0 with stderr output)
  4. Summarize governance decisions in the final report
```

---

## Phase 7: Learn from Decisions

### Process Routing Feedback

```yaml
routing_log:
  task_type: "code review with security focus"
  chosen_route: parallel_fork [code-review-security, testing]
  pattern_used: "Pattern B: Parallel Fork Swarm"
  outcome: success | partial | failed
  lesson: "For security reviews, parallel fork outperforms sequential"
  hooks_triggered: 3 PreToolUse validations, 0 blocked
```

### Build Pattern Library

See `references/routing-patterns.md` for proven routing decisions.
See `references/agent-teams-guide.md` for team composition patterns.

### Memory Integration

Use Claude's memory system to retain successful patterns across conversations:
- Which skill combinations work well
- Which execution patterns (fork vs inline vs team) fit which task types
- Which hook configurations prevented issues
- Newly generated skills and their use cases

---

## Decision Tree (Quick Reference)

```
New Task
├── Simple? (1 skill, 1 step)
│   └── Route directly to skill (INLINE, no fork)
│
├── Medium? (2-3 skills, sequential)
│   └── Pattern A: Sequential Forked Pipeline
│       └── Each step forks, summary passes forward
│
├── Complex? (3-5 skills, dependencies)
│   ├── Independent subtasks? → Pattern B: Parallel Fork Swarm
│   ├── Dependent subtasks?   → Pattern A: Sequential Fork
│   └── High risk?            → Pattern D: Governed Pipeline
│
├── Epic? (5+ skills, parallel + coordination)
│   ├── Claude Code → Pattern C: Agent Team
│   └── Claude.ai  → Split into phases, involve user
│
├── High Risk? (DB migrations, auth changes, production deploys)
│   └── Pattern D: Governed Pipeline (always)
│       └── INTENT.lock + risk-tier hooks + human gates
│
└── No skill matches?
    ├── One-off → Solve independently
    └── Recurring → Generate skill (with fork + hooks), then execute
```

---

## Best Practices

- **Always analyze first, never route blindly** — 10 seconds of analysis saves 10 minutes of wasted work
- **Fork by default for multi-step work** — Context isolation prevents pollution and enables governance
- **Use hooks for policy, not prompts** — Runtime enforcement beats instructional hope
- **Ask rather than guess** — Involve the user when scope is unclear
- **Skill descriptions are the source of truth** — Routing is based on description, not skill name
- **Use Agent Teams sparingly** — Only when parallel work provides real value (token costs!)
- **Summarize results** — After multi-step workflows, deliver an executive summary
- **Proactively report missing skills** — "A [X] skill would be useful for this task"
- **Log governance decisions** — Hook logs are your audit trail

---

## Appendix: Creating Forked Sub-Agent Skills

To make any existing skill forkable, add to its frontmatter:

```yaml
---
name: existing-skill
description: [Use directive pattern] ALWAYS invoke... Do not... directly.
context: fork
agent: [System prompt for the forked agent]
hooks:
  PreToolUse:
    - matcher: "Bash"
      hooks:
        - type: command
          command: ".forge/hooks/validate-command.sh"
  PostToolUse:
    - matcher: "Write|Edit"
      hooks:
        - type: command
          command: ".forge/hooks/log-changes.sh"
---
```

The `agent:` field becomes the forked agent's system prompt.
The `hooks:` field defines the policy island for that agent.
The parent agent never sees internal tool use — only the final summary.

### The Inverse: Sub-Agents That Load Skills

```yaml
---
name: api-developer
skills:
  - api-conventions
  - error-handling-patterns
---
```

Here the sub-agent defines the system prompt, and skills act as injected domain knowledge.

| Pattern | Who owns system prompt | Role of skills |
|---------|----------------------|----------------|
| `context: fork` on skill | Agent type in skill | Skill IS the task |
| `skills:` on sub-agent | Sub-agent | Skills are references |
