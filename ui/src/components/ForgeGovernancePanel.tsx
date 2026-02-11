/**
 * ForgeGovernancePanel.tsx
 * 
 * FORGE Governance & Observability panel for AutoForge's React UI.
 * Shows risk tier, skill activations, routing decisions, blocked tools,
 * intent drift warnings, and fork lifecycle in real-time.
 * 
 * INSTALLATION:
 *   1. Copy to autoforge/ui/src/components/ForgeGovernancePanel.tsx
 *   2. Add the useForgeEvents hook (see useForgeEvents.ts)
 *   3. Import and render in your layout:
 *      import { ForgeGovernancePanel } from './components/ForgeGovernancePanel'
 *      <ForgeGovernancePanel />
 */

import { useState, useEffect, useCallback, useRef } from 'react'

// ── Types ───────────────────────────────────────────────────────────────────

interface ForgeEvent {
  timestamp: string
  type: string
  session_id: string
  risk_tier: string
  data: Record<string, any>
}

interface ForgeState {
  risk_tier: string
  active_skills: string[]
  fork_count: number
  active_forks?: string[]
  active_agents?: string[]
  phase?: string
}

interface ForgeSummary {
  total_events: number
  event_counts: Record<string, number>
  unique_skills_activated: string[]
  tools_blocked: number
  intent_drift_warnings: number
  state: ForgeState
}

// ── Event Icons ─────────────────────────────────────────────────────────────

const EVENT_ICONS: Record<string, string> = {
  skill_activated: '🎯',
  skill_skipped: '⚠️',
  routing_decision: '🧭',
  tool_blocked: '⛔',
  tool_allowed: '✓',
  file_modified: '📝',
  bash_executed: '💻',
  intent_drift: '🔀',
  fork_spawned: '⑂',
  fork_completed: '✓',
  session_started: '▶️',
  session_ended: '🏁',
  risk_tier_changed: '🔒',
  gate_checkpoint: '🚧',
}

const TIER_COLORS: Record<string, { bg: string; text: string; border: string }> = {
  safe: { bg: 'bg-green-500/10', text: 'text-green-400', border: 'border-green-500/30' },
  elevated: { bg: 'bg-amber-500/10', text: 'text-amber-400', border: 'border-amber-500/30' },
  critical: { bg: 'bg-red-500/10', text: 'text-red-400', border: 'border-red-500/30' },
}

// ── API Helpers ──────────────────────────────────────────────────────────────

const API_BASE = '/api/forge'

async function fetchForge<T>(endpoint: string): Promise<T | null> {
  try {
    const res = await fetch(`${API_BASE}${endpoint}`)
    if (!res.ok) return null
    return await res.json()
  } catch {
    return null
  }
}

async function postForge(endpoint: string, body: Record<string, any>) {
  try {
    const res = await fetch(`${API_BASE}${endpoint}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    })
    return await res.json()
  } catch {
    return null
  }
}

// ── Component ───────────────────────────────────────────────────────────────

export function ForgeGovernancePanel() {
  const [summary, setSummary] = useState<ForgeSummary | null>(null)
  const [events, setEvents] = useState<ForgeEvent[]>([])
  const [expanded, setExpanded] = useState(true)
  const [activeTab, setActiveTab] = useState<'feed' | 'governance' | 'forks'>('feed')
  const eventSourceRef = useRef<EventSource | null>(null)

  // Fetch summary on mount and periodically
  const refreshSummary = useCallback(async () => {
    const data = await fetchForge<ForgeSummary>('/summary')
    if (data) setSummary(data)
  }, [])

  const refreshEvents = useCallback(async () => {
    const data = await fetchForge<ForgeEvent[]>('/events?limit=50')
    if (data) setEvents(data.reverse())
  }, [])

  useEffect(() => {
    refreshSummary()
    refreshEvents()
    const interval = setInterval(() => {
      refreshSummary()
      refreshEvents()
    }, 3000)
    return () => clearInterval(interval)
  }, [refreshSummary, refreshEvents])

  // SSE connection for real-time events
  useEffect(() => {
    const es = new EventSource(`${API_BASE}/events/stream`)
    eventSourceRef.current = es

    es.onmessage = (msg) => {
      try {
        const event: ForgeEvent = JSON.parse(msg.data)
        setEvents((prev) => [event, ...prev].slice(0, 100))
        // Refresh summary on significant events
        if (['tool_blocked', 'intent_drift', 'risk_tier_changed', 'session_ended'].includes(event.type)) {
          refreshSummary()
        }
      } catch {}
    }

    es.onerror = () => {
      es.close()
      // Reconnect after 10s
      setTimeout(() => {
        eventSourceRef.current = new EventSource(`${API_BASE}/events/stream`)
      }, 10000)
    }

    return () => es.close()
  }, [refreshSummary])

  // Risk tier change handler
  const handleTierChange = async (tier: string) => {
    await postForge('/risk-tier', { tier })
    refreshSummary()
  }

  const state = summary?.state
  const tierStyle = TIER_COLORS[state?.risk_tier || 'safe']

  if (!expanded) {
    return (
      <button
        onClick={() => setExpanded(true)}
        className={`fixed bottom-4 right-4 z-50 px-4 py-2 rounded-lg border
          ${tierStyle.bg} ${tierStyle.text} ${tierStyle.border}
          font-semibold text-sm shadow-lg hover:scale-105 transition-transform`}
      >
        ⚙ FORGE
        {(summary?.tools_blocked || 0) + (summary?.intent_drift_warnings || 0) > 0 && (
          <span className="ml-2 bg-red-500 text-white text-xs px-1.5 py-0.5 rounded-full">
            {(summary?.tools_blocked || 0) + (summary?.intent_drift_warnings || 0)}
          </span>
        )}
      </button>
    )
  }

  return (
    <div className="w-full bg-neutral-900 border border-neutral-700 rounded-xl overflow-hidden">
      {/* Header */}
      <div className="flex items-center justify-between px-4 py-3 border-b border-neutral-700">
        <div className="flex items-center gap-3">
          <span className="text-sm font-bold text-white">⚙ FORGE Governance</span>
          {/* Risk tier badge */}
          <button
            onClick={() => {
              const tiers = ['safe', 'elevated', 'critical']
              const current = state?.risk_tier || 'safe'
              const next = tiers[(tiers.indexOf(current) + 1) % tiers.length]
              handleTierChange(next)
            }}
            className={`px-2.5 py-0.5 rounded-full text-xs font-bold uppercase
              ${tierStyle.bg} ${tierStyle.text} ${tierStyle.border} border
              hover:brightness-125 transition-all cursor-pointer`}
            title="Click to cycle risk tier"
          >
            {state?.risk_tier || 'safe'}
          </button>
        </div>
        <button
          onClick={() => setExpanded(false)}
          className="text-neutral-500 hover:text-white text-sm"
        >
          ✕
        </button>
      </div>

      {/* Stats row */}
      <div className="grid grid-cols-4 gap-2 px-4 py-3 border-b border-neutral-800">
        <StatCard
          value={summary?.total_events || 0}
          label="Events"
          color="text-cyan-400"
        />
        <StatCard
          value={summary?.unique_skills_activated?.length || 0}
          label="Skills"
          color="text-green-400"
        />
        <StatCard
          value={summary?.tools_blocked || 0}
          label="Blocked"
          color={summary?.tools_blocked ? 'text-red-400' : 'text-neutral-600'}
        />
        <StatCard
          value={summary?.intent_drift_warnings || 0}
          label="Drift"
          color={summary?.intent_drift_warnings ? 'text-amber-400' : 'text-neutral-600'}
        />
      </div>

      {/* Active skills badges */}
      {state?.active_skills && state.active_skills.length > 0 && (
        <div className="px-4 py-2 border-b border-neutral-800">
          <div className="text-[10px] text-neutral-500 mb-1">Active Skills</div>
          <div className="flex flex-wrap gap-1">
            {state.active_skills.map((s) => (
              <span
                key={s}
                className="bg-cyan-900/30 text-cyan-400 px-2 py-0.5 rounded text-[10px] font-mono"
              >
                {s}
              </span>
            ))}
          </div>
        </div>
      )}

      {/* Tabs */}
      <div className="flex border-b border-neutral-800">
        {(['feed', 'governance', 'forks'] as const).map((tab) => (
          <button
            key={tab}
            onClick={() => setActiveTab(tab)}
            className={`flex-1 py-2 text-xs font-medium transition-colors
              ${activeTab === tab
                ? 'text-cyan-400 border-b-2 border-cyan-400'
                : 'text-neutral-500 hover:text-neutral-300'
              }`}
          >
            {tab === 'feed' ? '📋 Feed' : tab === 'governance' ? '🔒 Gov' : '⑂ Forks'}
          </button>
        ))}
      </div>

      {/* Tab content */}
      <div className="max-h-[400px] overflow-y-auto">
        {activeTab === 'feed' && <EventFeed events={events} />}
        {activeTab === 'governance' && <GovernanceFeed events={events} />}
        {activeTab === 'forks' && <ForksFeed events={events} />}
      </div>
    </div>
  )
}

// ── Sub-components ──────────────────────────────────────────────────────────

function StatCard({ value, label, color }: { value: number; label: string; color: string }) {
  return (
    <div className="bg-neutral-800/50 rounded-lg px-3 py-2 text-center">
      <div className={`text-lg font-bold ${color}`}>{value}</div>
      <div className="text-[10px] text-neutral-500">{label}</div>
    </div>
  )
}

function EventFeed({ events }: { events: ForgeEvent[] }) {
  if (events.length === 0) {
    return (
      <div className="p-8 text-center text-neutral-600 text-sm">
        No events yet. Start an agent to see activity.
      </div>
    )
  }

  return (
    <div className="divide-y divide-neutral-800/50">
      {events.slice(0, 50).map((e, i) => {
        const icon = EVENT_ICONS[e.type] || '•'
        const time = e.timestamp?.split('T')[1]?.split('.')[0] || ''
        const detail =
          e.data?.skill ||
          e.data?.command?.substring(0, 60) ||
          e.data?.file ||
          e.data?.pattern ||
          e.data?.message?.substring(0, 60) ||
          e.data?.tool ||
          ''

        const isError = e.type.includes('blocked') || e.type.includes('drift')
        const isSkill = e.type.includes('skill')
        const isRouting = e.type.includes('routing')
        const isFork = e.type.includes('fork')

        const textColor = isError
          ? 'text-red-400'
          : isSkill
          ? 'text-cyan-400'
          : isRouting
          ? 'text-purple-400'
          : isFork
          ? 'text-violet-400'
          : 'text-neutral-500'

        return (
          <div key={i} className="flex items-baseline gap-2 px-4 py-1.5 hover:bg-neutral-800/30">
            <span className="text-sm w-5 shrink-0">{icon}</span>
            <span className="text-[10px] text-neutral-600 font-mono w-14 shrink-0">{time}</span>
            <span className={`text-[11px] font-medium ${textColor} shrink-0`}>
              {e.type.replace(/_/g, ' ')}
            </span>
            <span className="text-[11px] text-neutral-600 truncate">{detail}</span>
          </div>
        )
      })}
    </div>
  )
}

function GovernanceFeed({ events }: { events: ForgeEvent[] }) {
  const govEvents = events.filter(
    (e) =>
      e.type.includes('blocked') ||
      e.type.includes('drift') ||
      e.type.includes('risk_tier') ||
      e.type.includes('gate')
  )

  if (govEvents.length === 0) {
    return (
      <div className="p-8 text-center text-neutral-600 text-sm">
        No governance events. The agent is operating within bounds.
      </div>
    )
  }

  return (
    <div className="divide-y divide-neutral-800/50">
      {govEvents.map((e, i) => {
        const isBlock = e.type === 'tool_blocked'
        const isDrift = e.type === 'intent_drift'
        const isTier = e.type === 'risk_tier_changed'

        return (
          <div key={i} className="px-4 py-2">
            <div className="flex items-center gap-2 mb-1">
              <span className={`text-xs font-bold ${isBlock ? 'text-red-400' : isDrift ? 'text-amber-400' : 'text-blue-400'}`}>
                {isBlock ? '⛔ BLOCKED' : isDrift ? '🔀 DRIFT' : isTier ? '🔒 TIER CHANGE' : '🚧 GATE'}
              </span>
              <span className="text-[10px] text-neutral-600">
                {e.timestamp?.split('T')[1]?.split('.')[0]}
              </span>
            </div>
            <div className="text-[11px] text-neutral-400">
              {isBlock && (
                <>
                  Command: <code className="text-red-300">{e.data?.command?.substring(0, 80)}</code>
                  {e.data?.pattern && (
                    <span className="text-neutral-600"> (matched: {e.data.pattern})</span>
                  )}
                </>
              )}
              {isDrift && (
                <>
                  File: <code className="text-amber-300">{e.data?.file}</code>
                  <span className="text-neutral-600"> outside approved scope</span>
                </>
              )}
              {isTier && (
                <>
                  <span className="text-neutral-500">{e.data?.from}</span>
                  <span className="text-neutral-600"> → </span>
                  <span className={e.data?.to === 'critical' ? 'text-red-400' : e.data?.to === 'elevated' ? 'text-amber-400' : 'text-green-400'}>
                    {e.data?.to}
                  </span>
                </>
              )}
            </div>
          </div>
        )
      })}
    </div>
  )
}

function ForksFeed({ events }: { events: ForgeEvent[] }) {
  const forkEvents = events.filter((e) => e.type.includes('fork'))

  if (forkEvents.length === 0) {
    return (
      <div className="p-8 text-center text-neutral-600 text-sm">
        No fork events. Agents are running in single-context mode.
      </div>
    )
  }

  return (
    <div className="divide-y divide-neutral-800/50">
      {forkEvents.map((e, i) => {
        const isSpawn = e.type === 'fork_spawned'
        return (
          <div key={i} className="flex items-center gap-3 px-4 py-2">
            <span className={`text-sm ${isSpawn ? 'text-violet-400' : 'text-green-400'}`}>
              {isSpawn ? '⑂' : '✓'}
            </span>
            <div>
              <div className="text-[11px] font-medium text-neutral-300">
                {e.data?.skill || 'unknown'}
                {e.data?.feature_id && (
                  <span className="text-neutral-500 ml-1">#{e.data.feature_id}</span>
                )}
              </div>
              <div className="text-[10px] text-neutral-600">
                {isSpawn ? 'spawned' : e.data?.status || 'completed'}
                {' · '}
                {e.timestamp?.split('T')[1]?.split('.')[0]}
              </div>
            </div>
          </div>
        )
      })}
    </div>
  )
}

export default ForgeGovernancePanel
