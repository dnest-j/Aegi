# Agent Teams & Sub-Agents Reference

Guide for using Agent Teams and Sub-Agents in Claude Code Opus 4.6.

## Prerequisite

```json
// In ~/.claude/settings.json or project settings:
{
  "env": {
    "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1"
  }
}
```

## Agent Teams vs. Sub-Agents

| Feature | Sub-Agents | Agent Teams |
|---------|------------|-------------|
| Communication | Only back to main agent | Between each other + to lead |
| Parallelism | Yes, but isolated | Yes, with coordination |
| Context | Own window, no sharing | Own window, messaging |
| Cost | Moderate | High (multiple instances) |
| Best for | Focused single tasks | Collaborative analysis |

## When to Use Agent Teams

- **Code Review**: Multiple reviewers with different perspectives
- **Debugging**: Test competing hypotheses in parallel
- **Feature Development**: Frontend, backend, tests in parallel
- **Research**: Investigate different aspects simultaneously

## When to Use Sub-Agents

- **Sequential Pipelines**: Step 1 → Step 2 → Step 3
- **Simple Delegation**: "Research X and report back"
- **Isolated Tasks**: No communication between agents needed

## Team Composition Patterns

### Security Audit Team
```
Lead: Orchestrator (coordinates findings)
├── Auth Reviewer: Auth flows, session handling, JWT
├── Input Validator: User inputs, SQL injection, XSS
├── DB Security: Queries, access controls, RLS
└── API Reviewer: Endpoints, rate limits, CORS
```

### Feature Development Team
```
Lead: Orchestrator (tracks progress)
├── Backend Dev: API, business logic, DB
├── Frontend Dev: UI components, state, UX
└── Test Engineer: Unit + integration tests
```

### Code Quality Team
```
Lead: Orchestrator (synthesizes report)
├── Bug Hunter: Logic errors, race conditions, edge cases
├── Performance Analyst: Bottlenecks, memory, complexity
└── Clean Code Reviewer: Patterns, readability, DRY
```

## Prompting Patterns for Agent Teams

### Create a Team
```
Create an Agent Team for [task]:
- Teammate 1: [Role] — Focus on [area]
- Teammate 2: [Role] — Focus on [area]
- Teammate 3: [Role] — Focus on [area]

Coordination: [How they should collaborate]
Result: [What the final output should be]
```

### With Mutual Review
```
After initial analysis: Each teammate reviews the findings
of the others and reports contradictions or additional concerns.
```

### With Effort Level Control
```
Teammate 1: Use high effort level (security is critical)
Teammate 2: Use medium effort level (performance scan)
Teammate 3: Use low effort level (style check)
```

## Display Modes (Claude Code)

### In-Process (Default)
All teammates in the main terminal. `Shift+Up/Down` to switch.

### Split-Pane (tmux/iTerm2)
Each teammate in its own pane. Requires tmux or iTerm2.
Better for visual overview with 3+ teammates.

## Token Cost Management

- Each teammate is a separate Claude instance
- Start with 2-3 teammates, scale up if needed
- Simple tasks: NO Agent Team (single session is enough)
- Reserve Agent Teams for high-value tasks
- Adjust effort level per teammate (not everything on "max")

## Known Limitations

- No session resumption (team must be recreated)
- No nesting (teams within teams not possible)
- Shutdown can be slow (teammates finish current task)
- VS Code terminal does not support split-pane mode
