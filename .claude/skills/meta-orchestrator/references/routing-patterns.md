# Routing Patterns Reference

Proven routing decisions for recurring task types. This file grows over time through experience.

## Software Development: End-to-End Feature

**Trigger**: "Build feature X", "Implement Y from start to finish"

```yaml
pipeline:
  - architecture-prd → Technical Spec
  - implementation → Code
  - testing → Tests
  - code-review-security → Review
mode: sequential_subagents
reason: Each step builds on the previous one
```

## Software Development: Codebase Review

**Trigger**: "Review the entire codebase", "Find all problems"

```yaml
agent_team:
  - code-review-security → Bugs, Anti-Patterns, Vulnerabilities
  - refactoring-performance → Performance, Maintainability
  - testing → Coverage Gaps, Missing Tests
mode: agent_team (parallel)
reason: Independent analysis perspectives that enrich each other
```

## Software Development: Bug Fix

**Trigger**: "Fix this bug", "Why does X crash?"

```yaml
pipeline:
  - code-review-security → Root Cause Analysis
  - implementation → Fix
  - testing → Regression Tests
mode: sequential_subagents
reason: First understand, then fix, then safeguard
```

## Software Development: Refactoring

**Trigger**: "Refactor module X", "Make the code better"

```yaml
pipeline:
  - refactoring-performance → Refactoring Plan
  - implementation → Execute
  - testing → Ensure nothing broke
  - code-review-security → Final Check
mode: sequential_subagents
reason: Structured approach prevents regressions
```

## Marketing: Content Campaign

**Trigger**: "Create content for campaign X", "Marketing material for launch"

```yaml
pipeline:
  - marketing-strategist → Strategy & Messaging
  - linkedin-viral-post → LinkedIn Posts
  - Canva MCP → Visual Designs
mode: sequential_subagents
reason: Strategy informs content, content informs design
```

## Marketing: LinkedIn Series

**Trigger**: "Create LinkedIn content series", "5 posts about topic X"

```yaml
pipeline:
  - marketing-strategist → Topics & Hooks
  - linkedin-viral-post → Write posts (x5)
mode: sequential_subagents
reason: Strategy layer before content production
```

## Create Presentation

**Trigger**: "Create presentation", "Pitch deck for investor"

```yaml
pipeline:
  - architecture-prd → Plan structure & content (for technical topics)
  - marketing-strategist → Messaging & positioning (for business topics)
  - pptx → Create slides
mode: sequential_subagents
reason: Content before form
```

## CRM + Automation Workflow

**Trigger**: "Automate lead process", "Set up CRM workflow"

```yaml
pipeline:
  - Close MCP → Analyze CRM data, statuses, pipelines
  - n8n MCP → Create automation workflow
  - Zapier MCP → Additional integrations
mode: sequential_subagents
reason: First understand data structure, then automate
```

## Database + Backend

**Trigger**: "Create database schema", "Set up API + DB"

```yaml
pipeline:
  - architecture-prd → Schema Design, API Spec
  - Supabase MCP → Migrations, RLS Policies, Edge Functions
  - implementation → Backend code
  - testing → API Tests
mode: sequential_subagents
reason: Design → Infrastructure → Code → Tests
```

## Professional Document Creation

**Trigger**: "Write report", "Create memo", "Business proposal"

```yaml
pipeline:
  - marketing-strategist → Strategy/messaging (if marketing context)
  - docx → Create Word document
  - pdf → Export PDF (if desired)
mode: single_or_sequential
reason: Content strategy optional, document creation always
```

## New Project Setup

**Trigger**: "Start new project", "Build new tool"

```yaml
pipeline:
  - architecture-prd → PRD + Tech Design
  - Supabase MCP → Database + Auth
  - implementation → Code structure
  - testing → Test setup
  - code-review-security → Initial Security Check
mode: sequential_subagents
reason: Foundation → Infrastructure → Code → Quality
```

## Skill Creation

**Trigger**: "Create new skill", "Build plugin"

```yaml
pipeline:
  - skill-creator (example) → Read best practices
  - plugin-creator → Create plugin structure
mode: sequential_subagents
reason: Learn patterns first, then apply
```

---

## Anti-Patterns (Do NOT route this way)

### ❌ Agent Team for Sequential Work
```yaml
# WRONG: Agent Team when steps depend on each other
agent_team:
  - architecture-prd → Design
  - implementation → Code (needs the design!)
# Implementation cannot run in parallel with architecture
```

### ❌ Sub-Agent for Independent Analysis
```yaml
# WRONG: Sequential when parallel would be better
pipeline:
  - code-review-security → Review
  - refactoring-performance → Performance
  - testing → Coverage
# These three are independent → use Agent Team!
```

### ❌ Generate Skill for One-Off Task
```yaml
# WRONG: Skill generation for a one-time research task
generate_skill: "one-time-market-analysis"
# Better: Solve directly with Web Search + existing skills
```

### ❌ Activate All Skills at Once
```yaml
# WRONG: Run every task through all skills
pipeline:
  - ALL skills in sequence
# Only activate relevant skills, ignore the rest
```
