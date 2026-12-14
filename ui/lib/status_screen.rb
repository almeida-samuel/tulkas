require "io/console"

module Tulkas
  # The terminal side of `tulkas web`: where to open it, and what the cases are doing.
  class StatusScreen
    LABEL_WIDTH = 20
    QUIET_EVENTS = %w[check task-ready task-created state-changed output-accepted].freeze
    ENTER, LEAVE = "\e[?1049h\e[?25l", "\e[?25h\e[?1049l"

    def initialize(workspace, version:, url:, other_urls: [], output: $stdout)
      @workspace, @version, @url, @other_urls, @output = workspace, version, url, other_urls, output
      @lock = Mutex.new
    end

    def open
      if @output.tty?
        @output.write(ENTER)
      else
        @output.puts "Tulkas #{@version} is running at #{@url}"
        @output.flush
      end
      refresh
    end

    def close
      return unless @output.tty?
      @output.write(LEAVE)
      @output.puts "Tulkas stopped."
    end

    def refresh
      return unless @output.tty?
      repositories = @workspace.repositories
      cases = repositories.flat_map(&:cases)
      @lock.synchronize do
        @repositories = repositories.map { |repository| [repository.name, summary(repository)] }
        @activity = activity(cases)
      end
      redraw
    end

    def redraw
      return unless @output.tty?
      rows, columns = @output.winsize
      rows, columns = 24, 80 if rows.zero? || columns.zero?
      @lock.synchronize do
        lines = lines(columns).first(rows - 1)
        @output.write("\e[H" + lines.map { |line| "#{line}\e[K" }.join("\r\n") + "\e[J")
        @output.flush
      end
    end

    private

    def lines(columns)
      title = "tulkas"
      hint = "(Ctrl+C to quit)"
      [
        "\e[1;36m#{title}\e[0m#{hint.rjust([columns - title.size, hint.size + 1].max)}",
        "",
        field("Status", "online", columns, "32"),
        field("Version", @version, columns),
        field("Web Interface", @url, columns, "1"),
        *@other_urls.map { |url| field("Through a tunnel", url, columns) },
        "",
        "Repositories",
        "-" * 12,
        "",
        *(@repositories.empty? ? ["No Claude Code session is running."] : @repositories.map { |name, (text, waiting)| field(name, text, columns, (waiting ? "33" : nil)) }),
        "",
        "Recent Activity",
        "-" * 15,
        "",
        *(@activity.empty? ? ["No cases yet. Open one in Claude Code with /run-case."] : @activity)
      ].map { |line| line.include?("\e") ? line : line[0, columns] }
    end

    def field(label, value, columns, color = nil)
      value = printable(value)[0, [columns - LABEL_WIDTH, 1].max]
      "#{printable(label)[0, LABEL_WIDTH - 2].ljust(LABEL_WIDTH)}#{color ? "\e[#{color}m#{value}\e[0m" : value}"
    end

    def summary(repository)
      waiting = repository.cases.count(&:waiting?)
      parts = [count(repository.sessions.size, "session"), count(repository.open_cases.size, "open case")]
      parts << "#{waiting} waiting for you" if waiting.positive?
      [parts.join(", "), waiting.positive?]
    end

    def count(number, noun)
      "#{number} #{noun}#{"s" unless number == 1}"
    end

    def activity(cases)
      cases.flat_map { |item| item.events.map { |event| [item, event] } }
        .reject { |_, event| QUIET_EVENTS.include?(event["type"]) }
        .sort_by { |_, event| event["ts"].to_s }.last(50).reverse
        .map do |item, event|
          time = begin
            Time.iso8601(event["ts"]).localtime.strftime("%d %b %H:%M:%S")
          rescue ArgumentError, TypeError
            "-"
          end
          printable("#{time.ljust(17)}#{event["type"].to_s.ljust(21)}#{event["task_id"].to_s.ljust(6)}#{item.repository.name}: #{item.title}")
        end
    end

    # Case files are data: never let them send control codes to the terminal.
    def printable(text)
      text.to_s.gsub(/[[:cntrl:]]/, " ")
    end
  end
end
