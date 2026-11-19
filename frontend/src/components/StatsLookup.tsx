import { useState, type FormEvent } from 'react'

type LinkStats = {
  short: string
  url: string
  clicks: number
}

function extractShortCode(input: string): string {
  const value = input.trim()

  if (!value) return ''

  // Allow users to enter a short code directly.
  if (/^[a-zA-Z0-9_-]+$/.test(value)) {
    return value
  }

  // Or paste a complete short URL.
  try {
    const parsed = new URL(value)

    if (!['http:', 'https:'].includes(parsed.protocol)) {
      return ''
    }

    // Only accept links issued by our configured short-link domain.
    const configuredBase = new URL(
      import.meta.env.VITE_PUBLIC_SHORT_URL_BASE ||
        'http://localhost:8080',
    )

    if (parsed.origin !== configuredBase.origin) {
      return ''
    }

    const segments = parsed.pathname.split('/').filter(Boolean)

    if (segments.length !== 2 || segments[0] !== 's') return ''

    const code = segments[1]

    return /^[a-zA-Z0-9_-]+$/.test(code) ? code : ''
  } catch {
    return ''
  }
}

export default function StatsLookup() {
  const [input, setInput] = useState('')
  const [stats, setStats] = useState<LinkStats | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState('')

  async function handleLookup(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()

    const shortCode = extractShortCode(input)

    setStats(null)
    setError('')

    if (!shortCode) {
      setError('Enter a valid Shrnk short code or short URL.')
      return
    }

    setLoading(true)

    try {
      const response = await fetch(
        `/stats/${encodeURIComponent(shortCode)}`,
      )

      if (response.status === 404) {
        throw new Error('Short link not found.')
      }

      if (!response.ok) {
        throw new Error('Unable to retrieve link statistics.')
      }

      const data: LinkStats = await response.json()
      setStats(data)
    } catch (err) {
      setError(
        err instanceof Error
          ? err.message
          : 'Something went wrong.',
      )
    } finally {
      setLoading(false)
    }
  }

  return (
    <section className="stats-lookup">
      <div className="stats-lookup-header">
        <span className="eyebrow">LINK ANALYTICS</span>
        <h2>Already have a short link?</h2>
        <p>
          Paste your Shrnk URL or short code to check
          how many clicks it has received. No account required.
        </p>
      </div>

      <form onSubmit={handleLookup}>
        <label htmlFor="lookup-input">
          Short URL or code
        </label>

        <div className="input-row">
          <input
            id="lookup-input"
            type="text"
            value={input}
            onChange={(event) => {
              setInput(event.target.value)
              setStats(null)
              setError('')
            }}
            placeholder="1868061f or http://localhost:8080/1868061f"
            required
          />

          <button type="submit" disabled={loading}>
            {loading ? 'Checking...' : 'Check stats'}
          </button>
        </div>
      </form>

      {error && (
        <p className="error-message" role="alert">
          {error}
        </p>
      )}

      {stats && (
        <div className="lookup-result" aria-live="polite">
          <div className="lookup-metric">
            <span className="result-label">TOTAL CLICKS</span>
            <strong>{stats.clicks.toLocaleString()}</strong>
          </div>

          <div className="lookup-details">
            <p>
              <span>Short code</span>
              <strong>{stats.short}</strong>
            </p>

            <p>
              <span>Original destination</span>
              <a
                href={stats.url}
                target="_blank"
                rel="noopener noreferrer"
              >
                {stats.url}
              </a>
            </p>
          </div>
        </div>
      )}
    </section>
  )
}
