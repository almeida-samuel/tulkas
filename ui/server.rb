# Starts the web interface and shows its status in the terminal until Ctrl+C.
require "puma"
require "puma/server"
require_relative "lib/access"
require_relative "lib/app"
require_relative "lib/host_requests"
require_relative "lib/live_updates"
require_relative "lib/status_screen"
require_relative "lib/workspace"

CONTAINER_PORT = 4747
# Every open browser tab keeps one thread busy with its live connection.
MAX_THREADS = 64

stop = Queue.new
%w[INT TERM].each { |signal| trap(signal) { Thread.new { stop << true } } }

workspace = Tulkas::Workspace.new("/state", home: ENV["TULKAS_HOME"])
updates = Tulkas::LiveUpdates.new(workspace)
Tulkas::App.set :workspace, workspace
Tulkas::App.set :host_requests, Tulkas::HostRequests.new(requests: "/requests", results: "/state/results")
key = ENV.fetch("TULKAS_KEY")

web = Rack::Builder.new do
  use Rack::Protection::HostAuthorization, **Tulkas::App::HOST_CHECK
  use(Tulkas::Access, key: key)
  # Repository names have no dots, so none can have this address.
  map("/live.stream") { run updates }
  map("/") { run Tulkas::App }
end

server = Puma::Server.new(web.to_app, nil, min_threads: 4, max_threads: MAX_THREADS)
server.add_tcp_listener("0.0.0.0", CONTAINER_PORT)
server.run

screen = Tulkas::StatusScreen.new(
  workspace,
  version: ENV.fetch("TULKAS_VERSION", "dev"),
  url: "http://127.0.0.1:#{ENV.fetch("TULKAS_PORT", CONTAINER_PORT)}/?key=#{key}",
  other_urls: Tulkas::App::ALLOWED_HOSTS.map { |host| "https://#{host}/?key=#{key}" }
)
screen.open
updates.on_change { screen.refresh }
updates.start

# Wakes up now and then so the screen follows the terminal's size.
screen.redraw until stop.pop(timeout: 2)
screen.close
# Live connections never finish on their own, so don't wait for them.
exit!(0)
