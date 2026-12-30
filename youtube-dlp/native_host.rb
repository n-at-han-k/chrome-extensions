#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "open3"
require "uri"
require "securerandom"
require "fileutils"

STDIN.binmode
STDOUT.binmode
STDOUT.sync = true

DOWNLOAD_DIR = File.expand_path(ENV.fetch("YOUTUBE_DLP_DIR", "~/Downloads/YouTube"))
FileUtils.mkdir_p(DOWNLOAD_DIR)

@jobs = {}
@workers = []
@jobs_lock = Mutex.new
@write_lock = Mutex.new

def send_message(message)
  payload = JSON.generate(message)
  @write_lock.synchronize do
    STDOUT.write([payload.bytesize].pack("L<") + payload)
  end
end

def update(job, state: nil, progress: nil, error: nil, file: nil)
  job[:state] = state if state
  job[:progress] = progress if progress
  job[:error] = error if error
  job[:file] = file if file
  send_message(type: "status", job: job)
end

def canonical_youtube_url(value)
  uri = URI.parse(value)
  return unless uri.is_a?(URI::HTTPS)

  host = uri.host&.downcase
  id = if host == "youtu.be"
         uri.path.split("/")[1]
       elsif %w[youtube.com www.youtube.com m.youtube.com music.youtube.com].include?(host)
         if uri.path == "/watch"
           URI.decode_www_form(uri.query.to_s).to_h["v"]
         else
           uri.path[%r{\A/(?:shorts|embed|live)/([\w-]{11})}, 1]
         end
       end
  return unless id&.match?(/\A[\w-]{11}\z/)

  "https://www.youtube.com/watch?v=#{id}"
rescue URI::InvalidURIError
  nil
end

def command_for(job)
  command = [
    "yt-dlp", "--newline", "--no-playlist", "--no-simulate",
    "--paths", "home:#{DOWNLOAD_DIR}",
    "--output", "%(title)s [%(id)s].%(ext)s",
    "--print", "after_move:YOUTUBE_DLP_FILE:%(filepath)s"
  ]
  command.concat(
    if job[:mode] == "audio"
      ["--extract-audio", "--audio-format", "mp3"]
    else
      ["--format", "bv*+ba/b", "--merge-output-format", "mp4", "--remux-video", "mp4"]
    end
  )
  command.concat(["--", job[:url]])
end

def download(job)
  update(job, progress: "Starting yt-dlp…")
  Open3.popen2e(*command_for(job), pgroup: true) do |_stdin, output, wait|
    @jobs_lock.synchronize { job[:pid] = wait.pid }
    Process.kill("TERM", -wait.pid) if job[:state] == "cancelling"

    output.each_line do |line|
      line = line.strip
      next if line.empty?

      if line.start_with?("YOUTUBE_DLP_FILE:")
        update(job, file: line.delete_prefix("YOUTUBE_DLP_FILE:"))
      else
        update(job, progress: line)
      end
    end

    if job[:state] == "cancelling"
      update(job, state: "cancelled", progress: "Download cancelled")
    elsif wait.value.success?
      update(job, state: "finished", progress: "Download complete")
    else
      update(job, state: "failed", error: "yt-dlp exited with status #{wait.value.exitstatus}")
    end
  end
rescue StandardError => e
  update(job, state: "failed", error: e.message)
ensure
  @jobs_lock.synchronize { job.delete(:pid) }
end

def start(message)
  url = canonical_youtube_url(message["url"])
  unless url
    send_message(type: "host-error", error: "Invalid YouTube video URL")
    return
  end

  mode = message["mode"] == "audio" ? "audio" : "video"
  existing = @jobs.values.find { |job| job[:url] == url && job[:mode] == mode && %w[running cancelling].include?(job[:state]) }
  if existing
    update(existing)
    return
  end

  job = {
    id: message["id"].to_s.match?(/\A\h{8}-(?:\h{4}-){3}\h{12}\z/) ? message["id"] : SecureRandom.uuid,
    url: url,
    mode: mode,
    state: "running",
    progress: "Queued"
  }
  @jobs[job[:id]] = job
  @workers << Thread.new { download(job) }
end

def cancel(message)
  job = @jobs[message["id"]]
  return unless job && job[:state] == "running"

  update(job, state: "cancelling", progress: "Cancelling download…")
  pid = @jobs_lock.synchronize { job[:pid] }
  Process.kill("TERM", -pid) if pid
rescue Errno::ESRCH
  nil
end

while (header = STDIN.read(4))
  length = header.unpack1("L<")
  break if length > 1_048_576

  begin
    message = JSON.parse(STDIN.read(length))
    case message["type"]
    when "start" then start(message)
    when "cancel" then cancel(message)
    when "list" then send_message(type: "snapshot", jobs: @jobs.values)
    end
  rescue JSON::ParserError => e
    send_message(type: "host-error", error: e.message)
  end
end

@workers.each(&:join)
