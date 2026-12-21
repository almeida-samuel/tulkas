require "json"

module Tulkas
  # How full the context window of a case's dispatcher and of each of its agents got. `tulkas web`
  # reads it from Claude Code's transcripts into context/<case-id>.json:
  #
  #   {"dispatcher": {model, now, peak} | null,
  #    "agents": [{agent, role, task, finished, model, now, peak}]}
  #
  # `now` is what the latest reply held, `peak` the most any reply held, both in tokens.
  class ContextUse
    # Over this share of its window, an agent is shown as nearly full.
    HIGH = 0.6
    # Context windows, from Anthropic's model pages. A model not listed shows tokens only.
    WINDOWS = [
      [/\[1m\]\z/, 1_000_000],
      [/\Aclaude-(fable|mythos|opus|sonnet|haiku)-5(-|\z)/, 1_000_000],
      [/\Aclaude-(opus-4-[678]|sonnet-4-6)(-|\z)/, 1_000_000],
      [/\Aclaude-(opus-4(-[15])?|sonnet-4(-5)?|haiku-4-5)(-\d{8})?\z/, 200_000]
    ].freeze

    Fill = Data.define(:model, :now, :peak, :window) do
      def share = window && peak.fdiv(window)

      def percent = share && (share * 100).round

      def now_percent = window && (now.fdiv(window) * 100).round

      def high? = share.to_f > HIGH
    end
    # One agent's run of one task.
    Run = Data.define(:task, :role, :finished, :fill)

    def self.window(model)
      override = ENV["TULKAS_CONTEXT_WINDOW"].to_i
      return override if override.positive?
      WINDOWS.find { |pattern, _| pattern.match?(model.to_s) }&.last
    end

    def self.fill(item)
      return unless item.is_a?(Hash) && item["peak"].is_a?(Integer) && item["peak"].positive?
      Fill.new(model: item["model"].to_s, now: item["now"].to_i, peak: item["peak"], window: window(item["model"]))
    end

    def initialize(file)
      @data = begin
        content = JSON.parse(File.read(file))
        content.is_a?(Hash) ? content : {}
      rescue SystemCallError, JSON::ParserError
        {}
      end
    end

    def any? = !dispatcher.nil? || runs.any?

    def dispatcher
      @dispatcher ||= self.class.fill(@data["dispatcher"])
    end

    def runs
      @runs ||= Array(@data["agents"]).grep(Hash).filter_map do |item|
        fill = self.class.fill(item)
        next unless fill && item["task"].is_a?(String)
        Run.new(task: item["task"], role: item["role"].to_s, finished: item["finished"] == true, fill:)
      end
    end

    # The fullest run of a task (a task can be retried).
    def of_task(task_id)
      fullest(runs.select { |run| run.task == task_id })
    end

    # The fullest run among some tasks, such as one role's.
    def of_tasks(task_ids)
      fullest(runs.select { |run| task_ids.include?(run.task) })
    end

    # Every run over the limit, fullest first.
    def high_runs
      runs.select { |run| run.fill.high? }.sort_by { |run| -run.fill.share }
    end

    private

    def fullest(list)
      list.max_by { |run| [run.fill.share || 0, run.fill.peak] }&.fill
    end
  end
end
