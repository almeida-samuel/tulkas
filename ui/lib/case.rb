require "json"
require "time"

module Tulkas
  # One case folder, as the case-protocol skill describes it. Also reads cases written before
  # version 1.0: one folder per task, and tasks.json as an object.
  class Case
    UNFINISHED = %w[pending ready running waiting awaiting-human escalated].freeze
    DOCUMENT_FOLDERS = %w[artifacts documents].freeze

    Option = Data.define(:text, :consequence, :recommended)
    # One thing to decide. Its text is nil when it is the whole question.
    Part = Data.define(:text, :options, :multiple)

    Question = Data.define(:id, :task_id, :addressed_to, :kind, :content) do
      # What can be answered by choosing, or nothing when the answer is free text. A request can list
      # several questions; older ones sometimes call them decisions.
      def parts
        whole = Part.new(text: nil, options: choices(content), multiple: false)
        several = %w[questions decisions].flat_map { |field| Array(content[field]).grep(Hash) }.map do |part|
          Part.new(text: part["question"].to_s, options: choices(part), multiple: part["multiple"] == true)
        end
        [whole, *several].select { |part| part.options.any? }
      end

      private

      def choices(source)
        options = source["options"].is_a?(Array) ? source["options"] : []
        options.filter_map do |option|
          option = {"option" => option} if option.is_a?(String)
          next unless option.is_a?(Hash) && option["option"]
          text = option["option"].to_s
          # A recommendation names an option, or only its letter.
          recommended = source["recommended"].to_s
          Option.new(text:, consequence: option["consequence"], recommended: !recommended.empty? && text.match?(/\A#{Regexp.escape(recommended)}(?!\w)/))
        end
      end
    end

    attr_reader :repository, :id, :path

    def initialize(repository, id, path)
      @repository = repository
      @id = id
      @path = path
    end

    def title
      id.sub(/\A\d{14}-/, "").tr("-", " ").capitalize
    end

    def context
      metadata["context"] || request[/\*\*Context:\*\*\s*(\S+)/, 1]
    end

    def branch
      metadata.dig("workspace", "branch")
    end

    def closure
      metadata["closure"] || closing_event&.fetch("data", nil) || {}
    end

    def status
      if closed? then "closed"
      elsif questions.any? then "waiting-for-you"
      elsif tasks.any? { |task| task["status"] == "escalated" } then "escalated"
      elsif tasks.any? { |task| UNFINISHED.include?(task["status"]) } then "in-progress"
      else "idle"
      end
    end

    def waiting?
      status == "waiting-for-you"
    end

    def closed?
      !metadata["closed_at"].nil? || !closing_event.nil?
    end

    def opened_at
      parse_time(metadata["opened_at"]) || parse_time(events.first&.fetch("ts", nil))
    end

    def last_activity_at
      parse_time(events.last&.fetch("ts", nil)) || opened_at
    end

    def request
      @request ||= read("request.md").to_s
    end

    def metadata
      @metadata ||= read_json("metadata.json", {})
    end

    def tasks
      @tasks ||= begin
        content = read_json("tasks.json", [])
        content = content["tasks"] if content.is_a?(Hash)
        Array(content).grep(Hash)
      end
    end

    # Tasks in creation order, each right after the task that asked for it, with its depth.
    def task_tree
      children = tasks.group_by { |task| task["parent"] }
      known = tasks.map { |task| task["id"] }
      roots = tasks.reject { |task| known.include?(task["parent"]) }
      seen = {}
      visit = lambda do |task, depth|
        next [] if seen[task["id"]]
        seen[task["id"]] = true
        [[task, depth]] + children.fetch(task["id"], []).flat_map { |child| visit.(child, depth + 1) }
      end
      roots.flat_map { |task| visit.(task, 0) }
    end

    # The task with its input, response, and result, wherever the case keeps them.
    def task(task_id)
      entry = tasks.find { |task| task["id"] == task_id }
      return unless entry

      file = read_json("tasks/#{task_id}.json", {})
      entry.merge(
        "input" => entry["input"] || file["input"] || read_json("tasks/#{task_id}/input.json", nil),
        "response" => entry["response"] || file["response"] || read_json("tasks/#{task_id}/output.json", nil),
        "result" => entry["result"] || read_json("tasks/#{task_id}.result.json", nil)
      )
    end

    def events
      @events ||= read("events.jsonl").to_s.each_line.filter_map do |line|
        event = JSON.parse(line)
        # Some cases name the type "event".
        event.merge("type" => event["type"] || event["event"]) if event.is_a?(Hash)
      rescue JSON::ParserError
        nil
      end
    end

    def tokens
      events.sum { |event| event.dig("data", "usage", "total_tokens").to_i }
    rescue TypeError
      0
    end

    def context_use
      @context_use ||= repository.context_use(id)
    end

    # Who is over the context limit, fullest first: [role or nil for the dispatcher, task ID, fill].
    def full_contexts
      @full_contexts ||= begin
        use = context_use
        dispatcher = use.dispatcher&.high? ? [[nil, nil, use.dispatcher]] : []
        dispatcher + use.high_runs.map { |run| [tasks.find { |task| task["id"] == run.task }&.fetch("role", nil), run.task, run.fill] }
      end
    end

    # Sending an answer stops the session, so it waits for an agent that still runs.
    def conversation
      @conversation ||= begin
        state, session = repository.conversation(id)
        state = :busy if state == :ready && session&.unfinished && tasks.any? { |task| task["status"] == "running" }
        [state, session]
      end
    end

    def terminal_command = repository.terminal_command(id)

    # Everything waiting for the operator's answer.
    def questions
      return [] if closed?
      @questions ||= human_requests + [unanswered_case_response].compact
    end

    # The task that raised a question.
    def source_of(question)
      task = tasks.find { |item| item["id"] == question.task_id }
      (tasks.find { |item| item["id"] == task["parent"] } if task && task["type"] == "human") || task
    end

    # The roles whose questions are waiting.
    def asked_by
      @asked_by ||= questions.filter_map { |question| source_of(question)&.fetch("role", nil) }
    end

    # What a task did, in the words of the agent that did it.
    def task_summary(task)
      response = task(task["id"])["response"]
      summary = response["summary"] if response.is_a?(Hash)
      summary if summary.is_a?(String)
    end

    def answers
      Dir.glob("#{path}/human/*.json").sort.filter_map do |file|
        answer = read_json("human/#{File.basename(file)}", nil)
        next unless answer.is_a?(Hash) && answer["response"]
        answer.merge("id" => answer["id"] || answer["request_id"] || File.basename(file, ".json"))
      end
    end

    def documents
      DOCUMENT_FOLDERS.flat_map { |folder| Dir.glob("#{path}/#{folder}/**/*") }
        .select { |file| File.file?(file) }.sort.map { |file| file.delete_prefix("#{path}/") }
    end

    # Only files listed as documents can be read, and never through a link that leaves the case.
    def document(name)
      return unless documents.include?(name)
      real = File.realpath("#{path}/#{name}")
      File.binread(real) if real.start_with?("#{File.realpath(path)}/")
    rescue SystemCallError
      nil
    end

    private

    def human_requests
      tasks.select { |task| task["status"] == "awaiting-human" }.map do |task|
        record = human_record(task)
        content = requested_by(task, record) || record || task(task["id"])["input"] || {}
        Question.new(
          id: task["human_request"] || task["id"],
          task_id: task["id"],
          addressed_to: content["addressed_to"] || task["role"],
          kind: content["kind"] || "question",
          content:
        )
      end
    end

    def human_record(task)
      return unless task["human_request"].to_s.match?(/\A[\w-]+\z/)
      record = read_json("human/#{task["human_request"]}.json", nil)
      record if record.is_a?(Hash)
    end

    # The request as the orchestrator wrote it, in the response of the task that raised it.
    def requested_by(task, record)
      response = task(task["parent"])&.fetch("response", nil)
      return unless response.is_a?(Hash)
      requests = Array(response["human_requests"]).grep(Hash)
      index = record&.fetch("source", nil).to_s[/human_requests\[(\d+)\]/, 1]
      return requests[index.to_i] if index

      siblings = tasks.select { |other| other["type"] == "human" && other["parent"] == task["parent"] }
      requests[siblings.index { |other| other["id"] == task["id"] } || 0]
    end

    def unanswered_case_response
      sent = events.rindex { |event| event["type"] == "case-response" }
      return unless sent
      return if events.drop(sent + 1).any? { |event| %w[human-response task-started].include?(event["type"]) }

      event = events[sent]
      data = event["data"].is_a?(Hash) ? event["data"] : {}
      response = task(event["task_id"])&.fetch("response", nil)
      content = (response["case_response"] if response.is_a?(Hash)) || data
      Question.new(id: "Case response", task_id: event["task_id"], addressed_to: "operator",
        kind: content["type"] || data["type"] || "case-response", content:)
    end

    def closing_event
      events.reverse_each.find { |event| event["type"] == "case-closed" }
    end

    def read(name)
      File.read("#{path}/#{name}", encoding: "UTF-8").scrub
    rescue SystemCallError
      nil
    end

    # A file can be caught half-written; the next change shows it complete.
    def read_json(name, default)
      content = read(name)
      content ? JSON.parse(content) : default
    rescue JSON::ParserError
      default
    end

    def parse_time(value)
      Time.iso8601(value).localtime if value
    rescue ArgumentError, TypeError
      nil
    end
  end
end
