require "net/http"
require "uri"
require "json"

class ImageGenerator
  API_BASE = "https://api.replicate.com/v1"
  MODEL = "cagliostrolab/animagine-xl-3.1"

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

    "anime style, masterpiece, best quality, highly detailed, cinematic lighting, " \
    "#{desc}, #{theme} atmosphere, beautiful scenery, vibrant colors, " \
    "studio ghibli inspired, no text, no watermark, no humans"
  end

  def self.run_prediction(prompt, token)
    headers = { "Content-Type" => "application/json", "Authorization" => "Bearer #{token}", "Prefer" => "wait" }
    body = {
      input: {
        prompt: prompt,
        negative_prompt: "lowres, bad anatomy, bad hands, text, watermark, signature, blurry, ugly",
        width: 1024,
        height: 1024,
        num_inference_steps: 28,
        guidance_scale: 7.0
      }
    }.to_json

    uri = URI("#{API_BASE}/models/#{MODEL}/predictions")
    res = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true, read_timeout: 120) do |http|
      http.post(uri.path, body, headers)
    end

    result = JSON.parse(res.body)

    # "Prefer: wait" returns synchronously if fast enough; otherwise poll
    if result["status"] == "succeeded"
      return result["output"].first
    end

    poll(result["id"] || result.dig("urls", "get"), token)
  end

  def self.poll(id_or_url, token)
    uri = id_or_url.start_with?("http") ? URI(id_or_url) : URI("#{API_BASE}/predictions/#{id_or_url}")
    headers = { "Authorization" => "Bearer #{token}" }

    45.times do
      sleep 2
      res = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) { |http| http.get(uri.request_uri, headers) }
      result = JSON.parse(res.body)

      return result["output"].first if result["status"] == "succeeded" && result["output"]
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
