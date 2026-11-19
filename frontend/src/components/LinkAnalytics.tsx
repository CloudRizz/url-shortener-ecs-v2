import { useState } from 'react'

type LinkStats = {
  short: string
  url: string
  clicks: number
}

type LinkAnalyticsProps = {
  shortCode: string
}

export default function LinkAnalytics({ shortCode }: LinkAnalyticsProps) {
  const [stats, setStats] = useState<LinkStats | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState('')

  async function fetchStats() {
    setLoading(true)
    setError('')

    try {
      const response = await fetch(
        `/stats/${encodeURIComponent(shortCode)}`,
      )

      if (!response.ok) {
        throw new Error(`Failed to retrieve statistics (${response.status})`)
      }

      const data: LinkStats = await response.json()
      setStats(data)
    } catch (err) {
      setError(
        err instanceof Error ? err.message : 'Something went wrong.',
      )
    } finally {
      setLoading(false)
    }
  }

  return (
    <section className="analytics-card">
      <h2>Link analytics</h2>
      <p>View click statistics for your shortened URL.</p>

      <button
        type="button"
        onClick={fetchStats}
        disabled={loading}
      >
        {loading ? 'Loading...' : stats ? 'Refresh statistics' : 'View statistics'}
      </button>

      {error && <p role="alert">{error}</p>}

      {stats && (
        <div aria-live="polite">
          <p>Total clicks: <strong>{stats.clicks}</strong></p>
          <p>Short code: {stats.short}</p>
          <p>Destination: {stats.url}</p>
        </div>
      )}
    </section>
  )
}
