require "json"
require "uri"

module Tulkas
  module Helpers
    STATUS_NAMES = {
      "waiting-for-you" => "Waiting for you", "in-progress" => "In progress",
      "awaiting-human" => "Waiting for you", "busy" => "Working", "needs-permission" => "Needs permission"
    }.freeze
    MARKDOWN = Redcarpet::Markdown.new(
      Redcarpet::Render::HTML.new(escape_html: true, safe_links_only: true),
      tables: true, fenced_code_blocks: true, autolink: true, strikethrough: true, no_intra_emphasis: true
    )

    def h(text)
      Rack::Utils.escape_html(text.to_s)
    end

    def repository_path(repository)
      "/#{escape_path(repository.name)}"
    end

    def case_path(item, view = nil)
      path = "#{repository_path(item.repository)}/cases/#{escape_path(item.id)}"
      view ? "#{path}?view=#{view}" : path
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
