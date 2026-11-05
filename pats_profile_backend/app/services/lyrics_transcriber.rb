require "net/http"
require "uri"
require "json"

# Transcribes a track's audio with Whisper on Replicate and stores the result on
# track.lyrics. nil means "not transcribed yet"; "" means "no words were found".
# Fix transcription mistakes by editing track.lyrics; it is never overwritten.
class LyricsTranscriber
  API_BASE = "https://api.replicate.com/v1"
  # openai/whisper
  MODEL_VERSION = "8099696689d249cf8b122d833c36ac3f75505c666a395ca40ef26f68e7d3d16e"
  NO_SPEECH_CUTOFF = 0.6
  POLL_INTERVAL = 3
  MAX_POLLS = 100

  def self.lyrics_for(track)
    return track.lyrics unless track.lyrics.nil?
    return "" unless track.audio.attached?

    lyrics = transcribe(track.audio)
    track.update!(lyrics: lyrics)
    lyrics
  end

  def self.transcribe(audio)
    token = ENV["REPLICATE_API_TOKEN"].presence
    raise "REPLICATE_API_TOKEN not set" unless token

    file_url = upload(audio, token)
    extract_lyrics(run_prediction(file_url, token))
  end

  # Whisper invents text over instrumental passages, so drop segments it
  # considers unlikely to be speech.
  def self.extract_lyrics(output)
    segments = output["segments"]
    return output["transcription"].to_s.strip if segments.blank?

    segments
      .reject { |segment| segment["no_speech_prob"].to_f > NO_SPEECH_CUTOFF }
      .map { |segment| segment["text"].to_s.strip }
      .reject(&:blank?)
      .join("\n")
  end

  # Active Storage URLs aren't reachable from Replicate in development, so send
  # the bytes through Replicate's Files API instead.
  def self.upload(audio, token)
    uri = URI("#{API_BASE}/files")
    request = Net::HTTP::Post.new(uri, "Authorization" => "Bearer #{token}")

    result = audio.open do |file|
      request.set_form(
        [ [ "content", file, { filename: "audio#{audio.filename.extension_with_delimiter}", content_type: audio.content_type } ] ],
        "multipart/form-data"
      )
      send_request(uri, request, read_timeout: 300)
    end

    result.dig("urls", "get") || raise("Replicate file upload returned no URL")
  end

  def self.run_prediction(file_url, token)
    uri = URI("#{API_BASE}/predictions")
    request = Net::HTTP::Post.new(uri, "Authorization" => "Bearer #{token}", "Content-Type" => "application/json")
    request.body = { version: MODEL_VERSION, input: { audio: file_url } }.to_json

    poll(send_request(uri, request).fetch("id"), token)
  end

  def self.poll(id, token)
    uri = URI("#{API_BASE}/predictions/#{id}")

    MAX_POLLS.times do
      sleep POLL_INTERVAL
      result = send_request(uri, Net::HTTP::Get.new(uri, "Authorization" => "Bearer #{token}"))

      case result["status"]
      when "succeeded" then return result["output"]
      when "failed", "canceled" then raise "Transcription #{result['status']}: #{result['error']}"
      end
    end

    raise "Transcription timed out"
  end

  def self.send_request(uri, request, read_timeout: 60)
    res = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true, read_timeout: read_timeout, write_timeout: read_timeout) do |http|
      http.request(request)
    end
    raise "Replicate request failed (#{res.code}): #{res.body}" unless res.is_a?(Net::HTTPSuccess)

    JSON.parse(res.body)
  end
end
