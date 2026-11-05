require "net/http"
require "uri"
require "json"

class ImageGenerator
  API_BASE = "https://api.replicate.com/v1"
  # cjwbw/animagine-xl-3.1
  MODEL_VERSION = "6afe2e6b27dad2d6f480b59195c221884b6acc589ff4d05ff0e5fc058690fbb9"

  def self.generate(mood)
    token = ENV["REPLICATE_API_TOKEN"].presence
    raise "REPLICATE_API_TOKEN not set" unless token

    prompt = build_prompt(mood)
    image_url = run_prediction(prompt, token)
    download(image_url)
  end

  def self.build_prompt(mood)
    desc = mood["description"].to_s.sub(/\.\z/, "").downcase
    theme = mood["theme"].to_s

    "no humans or people, no text, no watermark, dark fantasy style, " \
    "as detailed as possible, cinematic lighting, add dragons as the main characters, " \
    "#{desc} should be description of the dragon, beautiful scenery, dark colors" \
    "make sure the dragons are all based on #{desc} and within frame"
  end

  def self.run_prediction(prompt, token)
    headers = { "Content-Type" => "application/json", "Authorization" => "Bearer #{token}", "Prefer" => "wait" }
    body = {
      version: MODEL_VERSION,
      input: {
        prompt: prompt,
        negative_prompt: "lowres, bad anatomy, bad hands, text, watermark, signature, blurry, ugly",
        width: 1024,
        height: 1024,
        num_inference_steps: 28,
        guidance_scale: 7.0,
        seed: rand(2**31)
      }
    }.to_json

    uri = URI("#{API_BASE}/predictions")
    res = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true, read_timeout: 120) do |http|
      http.post(uri.path, body, headers)
    end

    Rails.logger.info "Replicate response (#{res.code}): #{res.body}"
    result = JSON.parse(res.body)

    # "Prefer: wait" returns synchronously if fast enough; otherwise poll
    return Array(result["output"]).first if result["status"] == "succeeded"

    poll(result["id"] || result.dig("urls", "get"), token)
  end

  def self.poll(id_or_url, token)
    raise "Replicate returned no prediction ID — check API token and model name" if id_or_url.nil?
    uri = id_or_url.start_with?("http") ? URI(id_or_url) : URI("#{API_BASE}/predictions/#{id_or_url}")
    headers = { "Authorization" => "Bearer #{token}" }

    45.times do
      sleep 2
      res = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) { |http| http.get(uri.request_uri, headers) }
      result = JSON.parse(res.body)

      return Array(result["output"]).first if result["status"] == "succeeded" && result["output"]
      raise "Image generation failed: #{result['error']}" if result["status"] == "failed"
    end

    raise "Image generation timed out"
  end

  def self.download(url)
    uri = URI(url)
    Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == "https") do |http|
      http.get(uri.request_uri).body
    end
  end
end
