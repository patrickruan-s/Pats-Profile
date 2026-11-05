require "test_helper"

class ImageGeneratorTest < ActiveSupport::TestCase
  Response = Struct.new(:code, :body)

  test "sends a different seed with each request so refreshes produce new images" do
    bodies = []
    fake_http = Object.new
    fake_http.define_singleton_method(:post) do |_path, body, _headers|
      bodies << JSON.parse(body)
      Response.new("201", { status: "succeeded", output: "https://example.com/i.png" }.to_json)
    end
    original = Net::HTTP.method(:start)
    Net::HTTP.define_singleton_method(:start) { |*_args, **_opts, &block| block.call(fake_http) }

    begin
      urls = 2.times.map { ImageGenerator.run_prediction("prompt", "token") }
    ensure
      Net::HTTP.define_singleton_method(:start, original)
    end

    assert_equal [ "https://example.com/i.png" ] * 2, urls
    seeds = bodies.map { |body| body.dig("input", "seed") }
    assert seeds.all?(Integer)
    assert_not_equal seeds.first, seeds.last
  end
end
