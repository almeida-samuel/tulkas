require "json"
require_relative "repository"
require_relative "team"

module Tulkas
  # Every repository being shown, and the Claude Code sessions running in them. `tulkas web` writes
  # this folder on the host:
  #
  #   revision                    a number that grows with every change
  #   sessions.json               the running sessions, as `claude agents --json` gives them
  #   contexts                    the contexts deployed to ~/.claude, one per line
  #   teams/<context>/            each deployed context's role files and organization.md
  #   repositories/<name>/path    where the repository is on the host
  #   repositories/<name>/context the context its cases use by default, if it sets one
  #   repositories/<name>/files/  a copy of its case folders
  #   repositories/<name>/openers/<case-id>.json  the session that opened a case, when it is known
  #   repositories/<name>/context-use/<case-id>.json  how full its agents' context windows got (see ContextUse)
  #   cleared                     the closed cases the operator took off the menu, one ID per line
  #   chat/session.json           the Tulkas conversation's session, once it started
  #   chat/messages.json          its messages, as [{from: "you" | "claude", text, at}]
  class Workspace
    # `unfinished` is a session whose turn is over while something it started still runs: usually a
    # forgotten shell, but it can be another agent.
    Session = Data.define(:id, :session_id, :name, :status, :folder, :background, :unfinished) do
      def busy? = status == "busy"

      def needs_permission? = status == "needs-permission"
    end

    # The conversation on the Tulkas tab. `session` is nil when it isn't running.
    Chat = Data.define(:session_id, :messages, :session) do
      def started? = !session_id.nil?

      def busy? = session&.busy? || false

      def needs_permission? = session&.needs_permission? || false
    end
    Message = Data.define(:from, :text, :at)

    def initialize(root, home: nil)
      @root = root
      @home = home
    end

    def revision
      read("revision")
    end

    # Repositories that need the operator first, then those with a session, then the rest.
    def repositories
      sessions = sessions_by_path
      paths.map { |name, path| build(name, path, sessions) }.sort_by do |repository|
        [repository.cases.any?(&:waiting?) ? 0 : 1, repository.sessions.any? ? 0 : 1, repository.name.downcase]
      end
    end

    def find(name)
      path = paths[name]
      build(name, path, sessions_by_path) if path
    end

    def contexts
      read("contexts").to_s.split("\n")
    end

    def cleared
      read("cleared").to_s.split("\n")
    end

    def chat
      id = parse(read("chat/session.json"), {})["session"]
      id = nil unless id.is_a?(String) && !id.empty?
      messages = Array(parse(read("chat/messages.json"), [])).filter_map do |item|
        next unless item.is_a?(Hash) && %w[you claude].include?(item["from"]) && item["text"].is_a?(String)
        Message.new(from: item["from"], text: item["text"], at: (Time.iso8601(item["at"]) rescue nil))
      end
      Chat.new(session_id: id, messages: id ? messages : [], session: id && sessions.find { |session| session.session_id == id })
    end

    def team(context)
      Team.read("#{@root}/teams/#{context}", context) if contexts.include?(context)
    end

    private

    def build(name, path, sessions)
      folder = "#{@root}/repositories/#{name}"
      Repository.new("#{folder}/files", name:, location: shorten(path), sessions: sessions.fetch(path, []),
        context: read("repositories/#{name}/context").to_s.strip, openers: "#{folder}/openers", usage: "#{folder}/context-use")
    end

    def paths
      Dir.children("#{@root}/repositories").to_h { |name| [name, read("repositories/#{name}/path")] }.compact
    end

    # A session can run in a subfolder, so it belongs to the closest repository above it.
    def sessions_by_path
      known = paths.values
      sessions.group_by do |session|
        known.select { |path| "#{session.folder}/".start_with?("#{path}/") }.max_by(&:length)
      end
    end

    def sessions
      JSON.parse(read("sessions.json") || "[]").map do |session|
        Session.new(id: session["id"], session_id: session["sessionId"], name: session["name"] || "Unnamed session",
          status: session_status(session), folder: session["cwd"], background: session["kind"] == "background",
          unfinished: session["status"] == "busy" && turn_over?(session))
      end
    rescue JSON::ParserError
      []
    end

    # A background session stays "busy" while any shell it left behind runs. Its state says whether
    # Claude itself stopped.
    def turn_over?(session)
      session["kind"] == "background" && %w[done blocked].include?(session["state"])
    end

    def session_status(session)
      if session["waitingFor"] then "needs-permission"
      elsif (session["status"] == "busy" && !turn_over?(session)) || %w[working running].include?(session["state"]) then "busy"
      elsif session["state"] == "blocked" then "waiting-for-you"
      else "idle"
      end
    end

    def parse(text, fallback)
      text ? JSON.parse(text) : fallback
    rescue JSON::ParserError
      fallback
    end

    def shorten(path)
      @home && path.start_with?("#{@home}/") ? path.sub(@home, "~") : path
    end

    def read(name)
      File.read("#{@root}/#{name}", encoding: "UTF-8").scrub
    rescue SystemCallError
      nil
    end
  end
end
