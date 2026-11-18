import { useState, type FormEvent } from 'react'
import './App.css'

type ShortenResponse = {
  short: string
  url: string
  short_url: string
}

const API_BASE_URL = 'http://localhost:8080'

function App() {
  const [url, setUrl] = useState('')
  const [result, setResult] = useState<ShortenResponse | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState('')
  const [copied, setCopied] = useState(false)

  const shortLink = result
    ? `${API_BASE_URL}/${encodeURIComponent(result.short)}`
    : ''

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    setError('')
    setResult(null)
    setCopied(false)

    try {
      const parsedUrl = new URL(url.trim())

      if (!['http:', 'https:'].includes(parsedUrl.protocol)) {
        throw new Error('Please enter a valid HTTP or HTTPS URL.')
      }
    } catch {
      setError('Enter a valid URL starting with https:// or http://')
      return
    }

    setLoading(true)

    try {
      const response = await fetch('/shorten', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ url: url.trim() }),
      })

      if (!response.ok) {
        throw new Error(`Unable to shorten URL (${response.status})`)
      }

      const data: ShortenResponse = await response.json()
      setResult(data)
    } catch (err) {
      setError(
        err instanceof Error ? err.message : 'Something went wrong.',
      )
    } finally {
      setLoading(false)
    }
  }

  async function handleCopy() {
    try {
      await navigator.clipboard.writeText(shortLink)
      setCopied(true)
    } catch {
      setError('Unable to copy automatically. Please copy the link manually.')
    }
  }

  return (
    <main className="app-shell">
      <header className="site-header">
        <div className="brand">
          <span className="brand-icon">↗</span>
          <span>LinkForge</span>
        </div>
        <span className="header-label">URL MANAGEMENT</span>
      </header>

      <section className="hero-section">
        <span className="eyebrow">SIMPLE. FAST. RELIABLE.</span>

        <h1>
          Short links.
          <br />
          <span>Clear insights.</span>
        </h1>

        <p className="hero-description">
          Turn long URLs into clean, shareable links in seconds.
          Built for speed, backed by cloud infrastructure.
        </p>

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
                onChange={(event) => setUrl(event.target.value)}
                required
              />

              <button type="submit" disabled={loading}>
                {loading ? 'Shortening...' : 'Shorten URL'}
              </button>
            </div>
          </form>

          {error && (
            <p className="error-message" role="alert">
              {error}
            </p>
          )}

          {result && (
            <div className="result-card" aria-live="polite">
              <div>
                <span className="result-label">YOUR SHORT LINK</span>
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
        </div>
      </section>

      <footer className="site-footer">
        Powered by FastAPI, Go, PostgreSQL and AWS ECS
      </footer>
    </main>
  )
}

export default App
