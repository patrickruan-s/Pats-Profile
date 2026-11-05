import { useState, useEffect, useRef } from 'react'
import { useParams, useNavigate } from 'react-router-dom'

const MOOD_POLL_INTERVAL_MS = 5000
const MOOD_POLL_MAX_ATTEMPTS = 120
const API_URL = import.meta.env.VITE_API_URL

const fetchMood = id => fetch(`${API_URL}/api/v1/tracks/${id}/mood`).then(r => r.json())

const moodSignature = mood =>
  JSON.stringify([mood?.energy, mood?.valence, mood?.palette, mood?.theme, mood?.description])

const IMAGE_STATUS_MESSAGES = {
  generating: "Creating an image from the song's lyrics...",
  downloading: 'Loading image...',
  unavailable: "The lyric image isn't ready yet. Please check back later.",
  refreshFailed: "Couldn't start a new image. Please try again.",
}

function ImageStatus({ status, color }) {
  return (
    <div
      role="status"
      style={{ display: 'flex', alignItems: 'center', gap: 8, color: 'rgba(255,255,255,0.75)', background: 'rgba(0,0,0,0.5)', backdropFilter: 'blur(8px)', border: '1px solid rgba(255,255,255,0.1)', borderRadius: 20, padding: '6px 14px', fontSize: 12 }}
    >
      {(status === 'generating' || status === 'downloading') && (
        <span
          aria-hidden="true"
          style={{ width: 14, height: 14, flexShrink: 0, borderRadius: '50%', border: `2px solid ${color}33`, borderTop: `2px solid ${color}`, animation: 'spin 1s linear infinite' }}
        />
      )}
      {IMAGE_STATUS_MESSAGES[status]}
      <style>{`@keyframes spin { to { transform: rotate(360deg) } }`}</style>
    </div>
  )
}

export default function VisualizerPage() {
  const { id } = useParams()
  const navigate = useNavigate()
  const canvasRef = useRef(null)
  const animFrameRef = useRef(null)
  const timeRef = useRef(0)

  const [track, setTrack] = useState(null)
  const [mood, setMood] = useState(null)
  const [imageUrl, setImageUrl] = useState(null)
  const [loadedImageUrl, setLoadedImageUrl] = useState(null)
  const [imagePending, setImagePending] = useState(false)
  const [imageUnavailable, setImageUnavailable] = useState(false)
  const [refreshRequesting, setRefreshRequesting] = useState(false)
  const [refreshFailed, setRefreshFailed] = useState(false)
  const [loading, setLoading] = useState(true)
  const [loadingMsg, setLoadingMsg] = useState('Analyzing mood...')
  const [error, setError] = useState(null)

  useEffect(() => {
    let cancelled = false

    // Fetch track list first, then the mood
    fetch(`${API_URL}/api/v1/tracks`)
      .then(r => r.json())
      .then(tracks => {
        const found = tracks.find(t => String(t.id) === String(id))
        if (!found) throw new Error('Track not found')
        if (cancelled) return null
        setTrack(found)
        setLoadingMsg('Painting your soundscape...')
        return fetchMood(id)
      })
      .then(data => {
        if (cancelled || !data) return
        setMood(data)
        setImageUrl(data.image_url || null)
        setLoading(false)
        setImagePending(Boolean(data.pending))
      })
      .catch(err => {
        if (cancelled) return
        setError(err.message)
        setLoading(false)
      })

    return () => {
      cancelled = true
    }
  }, [id])

  // While a background job runs, responses are only placeholders. Apply just the
  // finished result, and keep the old mood object if it's unchanged, because a
  // new one restarts the animation.
  useEffect(() => {
    if (!imagePending) return

    let cancelled = false
    let pollTimer

    const poll = (attempt = 1) => {
      pollTimer = setTimeout(() => {
        fetchMood(id)
          .then(data => {
            if (cancelled) return
            if (!data.pending) {
              setMood(current => (moodSignature(current) === moodSignature(data) ? current : data))
              setImageUrl(data.image_url || null)
              setImageUnavailable(false)
              setImagePending(false)
            } else if (attempt < MOOD_POLL_MAX_ATTEMPTS) {
              poll(attempt + 1)
            } else {
              setImageUnavailable(true)
              setImagePending(false)
            }
          })
          .catch(() => {
            if (cancelled) return
            if (attempt < MOOD_POLL_MAX_ATTEMPTS) {
              poll(attempt + 1)
            } else {
              setImageUnavailable(true)
              setImagePending(false)
            }
          })
      }, MOOD_POLL_INTERVAL_MS)
    }
    poll()

    return () => {
      cancelled = true
      clearTimeout(pollTimer)
    }
  }, [id, imagePending])

  const refreshImage = () => {
    setRefreshRequesting(true)
    setRefreshFailed(false)
    setImageUnavailable(false)

    fetch(`${API_URL}/api/v1/tracks/${id}/refresh_image`, { method: 'POST' })
      .then(r => {
        if (!r.ok) throw new Error('Refresh failed')
        setImagePending(true)
      })
      .catch(() => setRefreshFailed(true))
      .finally(() => setRefreshRequesting(false))
  }

  // Canvas animation
  useEffect(() => {
    if (!mood || !canvasRef.current) return

    const canvas = canvasRef.current
    const ctx = canvas.getContext('2d')
    const palette = mood.palette?.length ? mood.palette : ['#6366f1', '#8b5cf6', '#06b6d4', '#10b981', '#f59e0b']
    const energy = mood.energy ?? 0.5

    const resize = () => {
      canvas.width = window.innerWidth
      canvas.height = window.innerHeight
    }
    resize()
    window.addEventListener('resize', resize)

    const NUM_PARTICLES = 160
    const particles = Array.from({ length: NUM_PARTICLES }, () => ({
      x: Math.random() * canvas.width,
      y: Math.random() * canvas.height,
      vx: (Math.random() - 0.5) * energy * 0.7,
      vy: (Math.random() - 0.5) * energy * 0.7,
      size: Math.random() * 2.2 + 0.6,
      color: palette[Math.floor(Math.random() * palette.length)],
      alpha: Math.random() * 0.6 + 0.2,
    }))

    const NUM_BARS = 64

    const draw = () => {
      animFrameRef.current = requestAnimationFrame(draw)
      timeRef.current += 0.008

      const t = timeRef.current
      const w = canvas.width
      const h = canvas.height
      const cx = w / 2
      const cy = h / 2

      const bass = (Math.sin(t * 1.1) * 0.5 + 0.5) * energy

      // Trail fade — with mix-blend-mode:screen, dark pixels are transparent
      ctx.fillStyle = 'rgba(0, 0, 0, 0.18)'
      ctx.fillRect(0, 0, w, h)

      ctx.shadowBlur = 0
      ctx.globalAlpha = 1

      // Particles
      particles.forEach(p => {
        p.x += p.vx * (1 + bass * 1.5)
        p.y += p.vy * (1 + bass * 1.5)
        if (p.x < -5) p.x = w + 5
        if (p.x > w + 5) p.x = -5
        if (p.y < -5) p.y = h + 5
        if (p.y > h + 5) p.y = -5

        ctx.beginPath()
        ctx.arc(p.x, p.y, p.size * (1 + bass * 0.9), 0, Math.PI * 2)
        ctx.fillStyle = p.color
        ctx.globalAlpha = p.alpha
        ctx.fill()
      })

      ctx.globalAlpha = 1

      // Circular equalizer
      const baseR = Math.min(w, h) * 0.17
      const maxBar = baseR * 1.4

      for (let i = 0; i < NUM_BARS; i++) {
        const angle = (i / NUM_BARS) * Math.PI * 2 - Math.PI / 2
        const phase = (i / NUM_BARS) * Math.PI * 4

        const barAmt = Math.max(0,
          Math.sin(t * 1.4 + phase) * 0.35 +
          Math.sin(t * 3.1 + phase * 1.5) * 0.25 +
          Math.sin(t * 6.2 + phase * 0.7) * 0.15 +
          0.28
        ) * energy

        const barLen = barAmt * maxBar
        const color = palette[Math.floor((i / NUM_BARS) * palette.length) % palette.length]

        ctx.beginPath()
        ctx.moveTo(cx + Math.cos(angle) * baseR, cy + Math.sin(angle) * baseR)
        ctx.lineTo(cx + Math.cos(angle) * (baseR + barLen), cy + Math.sin(angle) * (baseR + barLen))
        ctx.strokeStyle = color
        ctx.lineWidth = 2
        ctx.globalAlpha = 0.9
        ctx.shadowColor = color
        ctx.shadowBlur = 10
        ctx.stroke()
      }

      ctx.shadowBlur = 0

      // Center orb
      const orbR = baseR * (0.85 + bass * 0.28)
      const orbGrad = ctx.createRadialGradient(cx, cy, 0, cx, cy, orbR)
      orbGrad.addColorStop(0, palette[0] + '66')
      orbGrad.addColorStop(0.5, palette[0] + '22')
      orbGrad.addColorStop(1, 'transparent')
      ctx.beginPath()
      ctx.arc(cx, cy, orbR, 0, Math.PI * 2)
      ctx.fillStyle = orbGrad
      ctx.globalAlpha = 0.9
      ctx.fill()

      const coreR = orbR * 0.09 * (1 + bass * 0.8)
      const coreGrad = ctx.createRadialGradient(cx, cy, 0, cx, cy, coreR)
      coreGrad.addColorStop(0, '#ffffffbb')
      coreGrad.addColorStop(1, 'transparent')
      ctx.beginPath()
      ctx.arc(cx, cy, coreR, 0, Math.PI * 2)
      ctx.fillStyle = coreGrad
      ctx.globalAlpha = 1
      ctx.fill()

      ctx.globalAlpha = 1
      ctx.shadowBlur = 0
    }

    draw()

    return () => {
      cancelAnimationFrame(animFrameRef.current)
      window.removeEventListener('resize', resize)
    }
  }, [mood])

  const primaryColor = mood?.palette?.[0] || '#6366f1'
  const imageLoaded = Boolean(imageUrl) && loadedImageUrl === imageUrl

  let imageStatus = null
  if (imagePending || refreshRequesting) imageStatus = 'generating'
  else if (refreshFailed) imageStatus = 'refreshFailed'
  else if (imageUnavailable) imageStatus = 'unavailable'
  else if (imageUrl && !imageLoaded) imageStatus = 'downloading'

  if (loading) {
    return (
      <div style={{ background: '#03030c', minHeight: '100vh', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 16 }}>
        <div style={{
          width: 56, height: 56, borderRadius: '50%',
          border: `2px solid ${primaryColor}33`,
          borderTop: `2px solid ${primaryColor}`,
          animation: 'spin 1s linear infinite'
        }} />
        <p style={{ color: 'rgba(255,255,255,0.45)', fontSize: 13, letterSpacing: '0.05em' }}>{loadingMsg}</p>
        {track && <p style={{ color: 'rgba(255,255,255,0.2)', fontSize: 11 }}>{track.title}</p>}
        <style>{`@keyframes spin { to { transform: rotate(360deg) } }`}</style>
      </div>
    )
  }

  if (error) {
    return (
      <div style={{ background: '#03030c', minHeight: '100vh', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 12 }}>
        <p style={{ color: 'rgba(255,100,100,0.8)', fontSize: 14 }}>{error}</p>
        <button onClick={() => navigate('/', { state: { tab: 'music' } })} style={{ color: 'rgba(255,255,255,0.4)', fontSize: 13, background: 'none', border: 'none', cursor: 'pointer' }}>
          ← Back to music
        </button>
      </div>
    )
  }

  return (
    <div style={{ background: '#03030c', minHeight: '100vh', overflow: 'hidden', position: 'relative' }}>

      {/* AI-generated background image */}
      {imageUrl && (
        <img
          src={imageUrl}
          alt=""
          onLoad={() => setLoadedImageUrl(imageUrl)}
          onError={() => setImageUnavailable(true)}
          style={{
            position: 'fixed', inset: 0,
            width: '100%', height: '100%',
            objectFit: 'cover',
            opacity: imageLoaded ? 0.55 : 0,
            transition: 'opacity 1.8s ease',
            zIndex: 0,
          }}
        />
      )}

      {/* Canvas — mix-blend-mode:screen makes black transparent, colors glow over image */}
      <canvas
        ref={canvasRef}
        style={{ position: 'fixed', inset: 0, width: '100%', height: '100%', zIndex: 1, mixBlendMode: 'screen' }}
      />

      {/* Top bar */}
      <div style={{ position: 'fixed', top: 0, left: 0, right: 0, display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '16px 20px', zIndex: 10 }}>
        <button
          onClick={() => navigate('/', { state: { tab: 'music' } })}
          style={{ color: 'rgba(255,255,255,0.65)', background: 'rgba(0,0,0,0.4)', backdropFilter: 'blur(8px)', border: '1px solid rgba(255,255,255,0.1)', borderRadius: 8, padding: '6px 14px', fontSize: 13, cursor: 'pointer', fontFamily: 'inherit' }}
        >
          ← Back
        </button>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
          {mood?.theme && (
            <div style={{ color: primaryColor, background: 'rgba(0,0,0,0.5)', backdropFilter: 'blur(8px)', border: `1px solid ${primaryColor}55`, borderRadius: 20, padding: '5px 14px', fontSize: 11, fontWeight: 600, letterSpacing: '0.1em', textTransform: 'uppercase' }}>
              {mood.theme}
            </div>
          )}
          <button
            onClick={refreshImage}
            disabled={imageStatus === 'generating'}
            style={{ color: 'rgba(255,255,255,0.65)', background: 'rgba(0,0,0,0.4)', backdropFilter: 'blur(8px)', border: '1px solid rgba(255,255,255,0.1)', borderRadius: 8, padding: '6px 14px', fontSize: 13, whiteSpace: 'nowrap', fontFamily: 'inherit', cursor: imageStatus === 'generating' ? 'not-allowed' : 'pointer', opacity: imageStatus === 'generating' ? 0.45 : 1 }}
          >
            ↻ Refresh image
          </button>
        </div>
      </div>

      {/* Track info */}
      {track && (
        <div style={{ position: 'fixed', top: 60, left: 0, right: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', zIndex: 10, pointerEvents: 'none' }}>
          <h1 style={{ color: 'rgba(255,255,255,0.92)', fontSize: 22, fontWeight: 700, letterSpacing: '-0.02em', margin: 0, textShadow: '0 2px 12px rgba(0,0,0,0.8)' }}>{track.title}</h1>
          {track.artist && <p style={{ color: 'rgba(255,255,255,0.45)', fontSize: 13, margin: '4px 0 0', textShadow: '0 1px 6px rgba(0,0,0,0.8)' }}>{track.artist}</p>}
        </div>
      )}

      {/* Bottom overlay */}
      <div style={{ position: 'fixed', bottom: 0, left: 0, right: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 10, padding: '24px 20px 32px', zIndex: 10, background: 'linear-gradient(to top, rgba(0,0,0,0.85) 0%, transparent 100%)' }}>
        {imageStatus && <ImageStatus status={imageStatus} color={primaryColor} />}
        {mood?.description && (
          <p style={{ color: 'rgba(255,255,255,0.3)', fontSize: 12, textAlign: 'center', maxWidth: 440, fontStyle: 'italic', margin: 0 }}>
            {mood.description}
          </p>
        )}
        {track?.audio_url && (
          <audio controls src={track.audio_url} style={{ width: '100%', maxWidth: 440 }} />
        )}
      </div>
    </div>
  )
}
