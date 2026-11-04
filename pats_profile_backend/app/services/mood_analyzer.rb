class MoodAnalyzer
  PROMPT = <<~PROMPT
    You are a music mood analyst. Analyze the mood of a song titled "%{title}" by "%{artist}".

    Return ONLY valid JSON with no markdown or explanation:
    {
      "energy": <float 0.0-1.0, where 0=calm and 1=intense>,
      "valence": <float 0.0-1.0, where 0=dark/melancholic and 1=bright/joyful>,
      "palette": [<exactly 5 hex color strings representing the visual mood>],
      "theme": <single word like "ethereal", "melancholic", "energetic", "dreamy", "aggressive">,
      "description": <one evocative sentence describing what you would see if this song were a visual>
    }
  PROMPT

  def self.analyze(title, artist)
    client = Anthropic::Client.new(api_key: ENV["ANTHROPIC_API_KEY"])

    response = client.messages.create(
      model: "claude-haiku-4-5-20251001",
      max_tokens: 300,
      messages: [
        { role: "user", content: format(PROMPT, title: title, artist: artist.presence || "Unknown Artist") }
      ]
    )

    raw = response.content.first.text.strip.gsub(/\A```(?:json)?\s*|\s*```\z/, "")
    JSON.parse(raw)
  end
end
