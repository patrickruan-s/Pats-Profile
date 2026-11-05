class MoodAnalyzer
  # Drives the animation until the real mood is ready. No theme or description,
  # since nothing is known about the song yet.
  DEFAULT_MOOD = {
    "energy" => 0.5,
    "valence" => 0.5,
    "palette" => [ "#6366f1", "#8b5cf6", "#06b6d4", "#10b981", "#f59e0b" ]
  }.freeze

  PROMPT = <<~PROMPT
    You are a music mood analyst. Analyze the mood of a song titled "%{title}" by "%{artist}".

    The words to the song are "%{lyrics}".

    Return ONLY valid JSON with no markdown or explanation:
    {
      "energy": <float 0.0-1.0, where 0=calm and 1=intense>,
      "valence": <float 0.0-1.0, where 0=dark/melancholic and 1=bright/joyful>,
      "palette": [<exactly 5 hex color strings representing the visual mood>],
      "theme": <single word like "ethereal", "melancholic", "energetic", "dreamy", "aggressive">,
      "description": <One paragraph describing the song based on its lyrics>
    }
  PROMPT

  def self.analyze(title, artist, lyrics)
    client = Anthropic::Client.new(api_key: ENV["ANTHROPIC_API_KEY"])

    response = client.messages.create(
      model: "claude-haiku-4-5-20251001",
      max_tokens: 600,
      messages: [
        { role: "user", content: format(PROMPT, title: title, artist: artist.presence || "Unknown Artist", lyrics: lyrics) }
      ]
    )
    raw = response.content.first.text.strip.gsub(/\A```(?:json)?\s*|\s*```\z/, "")
    JSON.parse(raw)
  end
end
