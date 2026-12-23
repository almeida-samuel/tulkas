require "json"
require "securerandom"

module Tulkas
  # Asks `tulkas web`, on the host, to run Claude Code: one file per request, one file per result.
  class HostRequests
    Result = Data.define(:ok, :message)
    TIMEOUT_SECONDS = 45

    def initialize(requests:, results:)
      @requests = requests
      @results = results
    end

    def start_case(repository, context:, text:)
      send_request(action: "start", repository: repository.name, context:, text:)
    end

    # With end_terminal, a terminal session that has the case open is ended first.
    def answer_case(item, text:, end_terminal: false)
      send_request(action: "answer", repository: item.repository.name, case: item.id, text:, end_terminal:)
    end

    # A message in the Tulkas conversation, which starts it when there is none.
    def chat(text:)
      send_request(action: "chat", text:)
    end

    # The next message starts a new conversation.
    def new_chat
      send_request(action: "new-chat")
    end

    # Takes closed cases off the menu. Their files stay.
    def clear_closed(items)
      send_request(action: "clear-closed", cases: items.map(&:id))
    end

    private

    def send_request(request)
      id = SecureRandom.hex(8)
      File.write("#{@requests}/#{id}.tmp", JSON.generate(request))
      File.rename("#{@requests}/#{id}.tmp", "#{@requests}/#{id}.json")
      wait_for("#{@results}/#{id}.json")
    end

    def wait_for(file)
      give_up_at = now + TIMEOUT_SECONDS
      until File.exist?(file)
        return Result.new(ok: false, message: "Claude Code took too long to respond. Check the sessions before trying again.") if now > give_up_at
        sleep 0.2
      end
      result = JSON.parse(File.read(file))
      Result.new(ok: result["ok"], message: result["message"])
    end

    def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end
end
