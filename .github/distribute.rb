# Sends a build to the external TestFlight groups, submitting it for review if
# Apple asks for that. Prints no tester or group names: this log is public.
require "base64"
require "json"
require "net/http"
require "openssl"

BUNDLE_ID = "com.ethanbischof.MileageTracker"
KEY = OpenSSL::PKey.read(ENV.fetch("KEY_P8"))

def token
  now = Time.now.to_i
  parts = [{ alg: "ES256", kid: ENV.fetch("KEY_ID"), typ: "JWT" },
           { iss: ENV.fetch("ISSUER_ID"), iat: now, exp: now + 600, aud: "appstoreconnect-v1" }]
  input = parts.map { |part| Base64.urlsafe_encode64(part.to_json, padding: false) }.join(".")
  signature = OpenSSL::ASN1.decode(KEY.sign("SHA256", input)).value.map { |n| n.value.to_s(2).rjust(32, "\0") }.join
  "#{input}.#{Base64.urlsafe_encode64(signature, padding: false)}"
end

def api(method, path, query: nil, data: nil)
  uri = URI("https://api.appstoreconnect.apple.com/v1/#{path}")
  uri.query = URI.encode_www_form(query) if query
  request = Net::HTTP.const_get(method).new(uri, "Authorization" => "Bearer #{token}", "Content-Type" => "application/json")
  request.body = { data: data }.to_json if data
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(request) }
  unless response.is_a?(Net::HTTPSuccess)
    codes = JSON.parse(response.body)["errors"].map { |error| "#{error["code"]}: #{error["title"]}" } rescue []
    abort "::error::#{method} #{path.split("/").first} failed, #{response.code} #{codes.join("; ")}"
  end
  response.body.to_s.empty? ? nil : JSON.parse(response.body)["data"]
end

app = api(:Get, "apps", query: { "filter[bundleId]" => BUNDLE_ID }).first or abort "::error::App not found"
groups = api(:Get, "betaGroups", query: { "filter[app]" => app["id"], "filter[isInternalGroup]" => false })
puts "External groups: #{groups.count}"
exit if groups.empty? # Internal groups get new builds by themselves.

# Apple usually needs 5 to 30 minutes to process an upload.
build = nil
60.times do
  build = api(:Get, "builds", query: { "filter[app]" => app["id"], "filter[version]" => ENV.fetch("BUILD_NUMBER") }).first
  state = build&.dig("attributes", "processingState")
  abort "::error::Apple couldn't process the build: #{state}" if %w[FAILED INVALID].include?(state)
  break if state == "VALID"
  build = nil
  sleep 60
end
abort "::error::The build is still processing after an hour" unless build
if ENV["DRY_RUN"]
  puts "Dry run: build found"
  exit
end

notes = { whatsNew: "Monthly update, so the app keeps working. Install it over the version you have to keep your drives." }
existing = api(:Get, "builds/#{build["id"]}/betaBuildLocalizations")
if existing.empty?
  api(:Post, "betaBuildLocalizations", data: { type: "betaBuildLocalizations", attributes: notes.merge(locale: "en-US"),
      relationships: { build: { data: { type: "builds", id: build["id"] } } } })
else
  existing.each { |item| api(:Patch, "betaBuildLocalizations/#{item["id"]}", data: { type: "betaBuildLocalizations", id: item["id"], attributes: notes }) }
end

detail = api(:Get, "builds/#{build["id"]}/buildBetaDetail")
api(:Patch, "buildBetaDetails/#{detail["id"]}", data: { type: "buildBetaDetails", id: detail["id"], attributes: { autoNotifyEnabled: true } })
groups.each { |group| api(:Post, "betaGroups/#{group["id"]}/relationships/builds", data: [{ type: "builds", id: build["id"] }]) }

state = api(:Get, "builds/#{build["id"]}/buildBetaDetail").dig("attributes", "externalBuildState")
if state == "READY_FOR_BETA_SUBMISSION"
  api(:Post, "betaAppReviewSubmissions", data: { type: "betaAppReviewSubmissions",
      relationships: { build: { data: { type: "builds", id: build["id"] } } } })
  state = "submitted for review"
end
puts "Sent to #{groups.count} external group(s), state: #{state}"
