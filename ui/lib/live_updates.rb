module Tulkas
  # Watches for changes and tells every open page to refresh itself (server-sent events).
  # `tulkas web` raises the revision on the host whenever it copies a change. This polls because file notifications don't reach containers reliably on macOS.
  class LiveUpdates
    POLL_SECONDS = 1
    HEARTBEAT_SECONDS = 15
    HEADERS = {"content-type" => "text/event-stream", "cache-control" => "no-store"}.freeze
    REFRESH = "id: refresh\ndata: <turbo-stream action=\"refresh\"></turbo-stream>\n\n"

    def initialize(workspace)
      @workspace = workspace
      @pages = []
      @listeners = []
      @lock = Mutex.new
    end

    def on_change(&block)
      @listeners << block
    end

    def start
      Thread.new do
        last = @workspace.revision
        loop do
          sleep POLL_SECONDS
          current = @workspace.revision
          next if current == last
          last = current
          broadcast
        rescue => error
          warn "tulkas: could not check the case files: #{error.message}"
        end
      end
    end

    def broadcast
      @lock.synchronize { @pages.dup }.each { |page| page << REFRESH }
      @listeners.each(&:call)
    end

    def call(env)
      # A page that reconnects may have missed a change.
      reconnected = env.key?("HTTP_LAST_EVENT_ID")
      [200, HEADERS.dup, ->(stream) { serve(stream, reconnected) }]
    end

    private

    def serve(stream, reconnected)
      page = Queue.new
      page << REFRESH if reconnected
      @lock.synchronize { @pages << page }
      stream.write("retry: 2000\nid: connected\ndata:\n\n")
      loop { stream.write(page.pop(timeout: HEARTBEAT_SECONDS) || ": still here\n\n") }
    rescue IOError, SystemCallError
      # The page was closed.
    ensure
      @lock.synchronize { @pages.delete(page) }
      stream.close
    end
  end
end
