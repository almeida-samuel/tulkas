require "json"
require "uri"

module Tulkas
  module Helpers
    STATUS_NAMES = {
      "waiting-for-you" => "Waiting for you", "in-progress" => "In progress",
      "awaiting-human" => "Waiting for you", "busy" => "Working", "needs-permission" => "Needs permission"
    }.freeze
    # What the operator is being asked for, by the kind of request or case response.
    ASKS = {
      "approval" => "Your approval is needed", "judgment" => "Your decision is needed",
      "physical-action" => "Something for you to do", "external-information" => "Information is needed",
      "deliverable" => "The result is ready for you", "blocking-findings" => "Something blocks this case",
      "information-needed" => "Information is needed"
    }.freeze
    MENU = {
      "Waiting for you" => %w[waiting-for-you], "In progress" => %w[in-progress escalated],
      "Idle" => %w[idle], "Closed" => %w[closed]
    }.freeze
    MARKDOWN = Redcarpet::Markdown.new(
      Redcarpet::Render::HTML.new(escape_html: true, safe_links_only: true),
      tables: true, fenced_code_blocks: true, autolink: true, strikethrough: true, no_intra_emphasis: true
    )

    def h(text)
      Rack::Utils.escape_html(text.to_s)
    end

    def repositories
      @repositories ||= settings.workspace.repositories
    end

    # Every case by what it is doing, the latest activity first, without the closed ones the operator cleared.
    def menu
      cleared = settings.workspace.cleared
      cases = repositories.flat_map(&:cases).reject { |item| item.closed? && cleared.include?(item.id) }.sort_by { |item| item.last_activity_at || Time.at(0) }.reverse
      MENU.transform_values { |statuses| cases.select { |item| statuses.include?(item.status) } }.reject { |_, items| items.empty? }
    end

    # Where a case can start, as [value, label]: a repository that sets no context is offered with each one.
    def places
      repositories.sort_by { |repository| repository.name.downcase }.flat_map do |repository|
        next [[repository.name, "#{repository.name} (#{repository.context})"]] unless repository.context.empty?
        settings.workspace.contexts.map { |context| ["#{repository.name} #{context}", "#{repository.name} (#{context})"] }
      end
    end

    # A host folder, with the home folder as ~.
    def home_path(path)
      home = ENV["TULKAS_HOME"].to_s
      !home.empty? && path.to_s.start_with?("#{home}/") ? path.sub(home, "~") : path.to_s
    end

    def role_name(id)
      (@tree && @tree.name_of(id)) || humanize(id)
    end

    def ask(kind)
      ASKS.fetch(kind.to_s) { "Your answer is needed" }
    end

    # One line on what a case that isn't waiting for the operator is doing.
    def headline(item, working)
      case item.status
      when "closed" then "Closed#{": #{humanize(item.closure["reason"]).downcase}" if item.closure["reason"].is_a?(String)}"
      when "escalated" then "A problem is moving up to someone who can settle it"
      when "idle" then "Nothing is running in this case"
      else working.any? ? "#{sentence(working)} #{working.one? ? "is" : "are"} working" : "Between tasks"
      end
    end

    def sentence(names)
      names.size > 1 ? "#{names[0..-2].join(", ")} and #{names.last}" : names.first.to_s
    end

    def current(here)
      here ? %( aria-current="page") : ""
    end

    def repository_path(repository)
      "/#{escape_path(repository.name)}"
    end

    def case_path(item, **query)
      path = "#{repository_path(item.repository)}/cases/#{escape_path(item.id)}"
      query.any? ? "#{path}?#{URI.encode_www_form(query)}" : path
    end

    def task_path(item, task_id)
      "#{case_path(item)}/tasks/#{escape_path(task_id)}"
    end

    def document_path(item, name)
      "#{case_path(item)}/documents/#{name.split("/").map { |part| escape_path(part) }.join("/")}"
    end

    def status_badge(status)
      name = STATUS_NAMES.fetch(status.to_s) { humanize(status) }
      %(<span class="status status-#{h(status)}">#{h(name)}</span>)
    end

    def humanize(text)
      text.to_s.tr("_-", "  ").strip.then { |words| words.empty? ? "" : words[0].upcase + words[1..] }
    end

    def markdown(text)
      MARKDOWN.render(text.to_s)
    end

    def time(value)
      value ? value.strftime("%d %b %Y, %H:%M") : "unknown"
    end

    def event_time(event)
      Time.iso8601(event["ts"]).localtime.strftime("%d %b %H:%M:%S")
    rescue ArgumentError, TypeError
      "unknown"
    end

    def ago(value)
      return "unknown" unless value
      seconds = [Time.now - value, 0].max
      count, unit =
        if seconds < 60 then return "just now"
        elsif seconds < 3600 then [seconds / 60, "minute"]
        elsif seconds < 86_400 then [seconds / 3600, "hour"]
        else [seconds / 86_400, "day"]
        end
      plural(count.to_i, unit) + " ago"
    end

    def plural(count, noun)
      "#{number(count)} #{noun}#{"s" unless count == 1}"
    end

    # How full a context window got: "62% of 1,000,000 tokens", or only tokens for an unknown model.
    def fill_text(fill)
      fill.percent ? "#{fill.percent}% of #{number(fill.window)} tokens" : "#{number(fill.peak)} tokens"
    end

    def number(value)
      value.to_s.reverse.scan(/\d{1,3}/).join(",").reverse
    end

    # Case data has no fixed shape below its top fields, so any JSON value can be shown.
    def data(value)
      case value
      when nil, "", [], {} then %(<span class="none">none</span>)
      when Hash
        rows = value.map { |key, item| "<dt>#{h(humanize(key))}</dt><dd>#{data(item)}</dd>" }
        %(<dl class="data">#{rows.join}</dl>)
      when Array then %(<ul class="data">#{value.map { |item| "<li>#{data(item)}</li>" }.join}</ul>)
      when true then "yes"
      when false then "no"
      else %(<span class="text">#{h(value)}</span>)
      end
    end

    private

    def escape_path(text)
      URI.encode_uri_component(text.to_s)
    end
  end
end
