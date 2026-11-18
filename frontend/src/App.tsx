import { useState, type FormEvent } from 'react'
import LinkAnalytics from './components/LinkAnalytics'
import StatsLookup from './components/StatsLookup'
import './App.css'

type ShortenResponse = {
  short: string
  url: string
  short_url: string
}

// Public base URL for generated short links.
// Configured through frontend/.env during local development.
const API_BASE_URL =
  import.meta.env.VITE_PUBLIC_SHORT_URL_BASE || 'http://localhost:8080'

function App() {
  const [url, setUrl] = useState('')
  const [result, setResult] = useState<ShortenResponse | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState('')
  const [copied, setCopied] = useState(false)

  const shortLink = result
    ? `${API_BASE_URL.replace(/\/+$/, '')}/s/${encodeURIComponent(result.short)}`
    : ''

  // Validate and submit the destination URL.
  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()

    setError('')
    setResult(null)
    setCopied(false)

    const destinationUrl = url.trim()

    try {
      const parsedUrl = new URL(destinationUrl)

      if (!['http:', 'https:'].includes(parsedUrl.protocol)) {
        throw new Error('Unsupported URL protocol')
      }
    } catch {
      setError('Enter a valid URL starting with https:// or http://')
      return
    }

    setLoading(true)

    try {
      // Vite forwards /shorten requests to FastAPI locally.
      const response = await fetch('/shorten', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          url: destinationUrl,
        }),
      })

      if (!response.ok) {
        throw new Error(`Unable to shorten URL (${response.status})`)
      }

      const data: ShortenResponse = await response.json()

      setResult(data)
    } catch (err) {
      setError(
        err instanceof Error
          ? err.message
          : 'Something went wrong. Please try again.',
      )
    } finally {
      setLoading(false)
    }
  }

  // Copy the generated short URL.
  async function handleCopy() {
    if (!shortLink) return

    try {
      await navigator.clipboard.writeText(shortLink)

      setCopied(true)
      setError('')
    } catch {
      setError(
        'Unable to copy automatically. Please copy the link manually.',
      )
    }
  }

  return (
    <main className="app-shell">
      {/* Header */}
      <header className="site-header">
        <div className="brand">
          <span>
            Shrnk<span className="brand-period">.</span>
          </span>
        </div>

        <span className="header-label">BY TWRZ</span>
      </header>

      {/* Homepage hero */}
      <section className="hero-section">
        <span className="eyebrow">
          SIMPLE. FAST. RELIABLE.
        </span>

        <h1>
          Long links.
          <br />
          <span>Made simple.</span>
        </h1>

        <p className="hero-description">
          Shorten, share and track your links.
          No account required.
        </p>

        {/* URL shortening card */}
        <div className="shortener-card">
          <form onSubmit={handleSubmit}>
            <label htmlFor="destination-url">
              Enter your destination URL
            </label>

            <div className="input-row">
              <input
                id="destination-url"
                type="url"
                placeholder="https://example.com/your-long-url"
                value={url}
                onChange={(event) => {
                  setUrl(event.target.value)
                  setCopied(false)
                }}
                autoComplete="url"
                required
              />

              <button
                type="submit"
                disabled={loading}
              >
                {loading ? 'Shortening...' : 'Shrnk my link →'}
              </button>
            </div>
          </form>

          {/* Error handling */}
          {error && (
            <p className="error-message" role="alert">
              {error}
            </p>
          )}

          {/* Generated short link */}
          {result && (
            <div className="result-card" aria-live="polite">
              <div>
                <span className="result-label">
                  YOUR SHORT LINK
                </span>

                <a
                  href={shortLink}
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  {shortLink}
                </a>
              </div>

              <button
                type="button"
                className="copy-button"
                onClick={handleCopy}
              >
                {copied ? 'Copied!' : 'Copy link'}
              </button>
            </div>
          )}

          {/* Analytics for the newly generated link */}
          {result && (
            <LinkAnalytics
              key={result.short}
              shortCode={result.short}
            />
          )}
        </div>

        {/* Product highlights */}
        <div className="feature-highlights">
          <span>⚡ Fast</span>
          <span>↗ Click analytics</span>
          <span>✓ No signup</span>
        </div>
      </section>

      {/* Public statistics lookup */}
      <StatsLookup />

      {/* Footer */}
      <footer className="site-footer">
        Shrnk by TWRZ · Short links. Real insights.
      </footer>
    </main>
  )
}

export default App
