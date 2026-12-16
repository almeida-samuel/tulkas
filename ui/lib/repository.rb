require "shellwords"
require_relative "case"

module Tulkas
  # The case folders of one repository, read from disk every time. Nothing here writes.
  class Repository
    CASES = "docs/tulkas/cases"
    WORKTREES = ".tulkas/worktrees"

    attr_reader :name, :location, :sessions, :context

    def initialize(root, name:, location:, sessions: [], context: "", openers: nil)
      @root = root
      @name = name
      @location = location
      @sessions = sessions
      @context = context
      @openers = openers
    end

    # Newest first, with the ones waiting for the operator at the top.
    def cases
      @cases ||= folders.map { |id, path| Case.new(self, id, path) }.sort_by(&:id).reverse
        .partition(&:waiting?).flatten
    end

    def open_cases = cases.reject(&:closed?)

    def closed_cases = cases.select(&:closed?)

    def find(id)
      path = folders[id]
      Case.new(self, id, path) if path
    end

    # Whether the session that opened a case can take an answer now, and that session if it is running.
    def conversation(case_id)
      opener = opener_of(case_id)
      return [:unknown, nil] unless opener
      session = session_of(opener)
      state =
        if session.nil? then :ready
        elsif session.needs_permission? then :needs_permission
        elsif session.busy? then :busy
        elsif session.background then :ready
        else :in_terminal
        end
      [state, session]
    end

    # What opens a case's conversation in a terminal, when it is known. Claude Code resumes a session
    # only from the folder it ran in, and a background one only after it stops, so that one is attached.
    def terminal_command(case_id)
      opener = opener_of(case_id)
      return unless opener
      session = session_of(opener)
      open = session&.background && session.id ? ["claude", "attach", session.id] : ["claude", "--resume", opener["session"]]
      "cd #{Shellwords.escape(opener["folder"])} && #{Shellwords.join(open)}"
    end

    private

    def opener_of(case_id)
      opener = JSON.parse(File.read("#{@openers}/#{case_id}.json"))
      opener if opener.is_a?(Hash) && opener["session"] && opener["folder"]
    rescue SystemCallError, JSON::ParserError
      nil
    end

    def session_of(opener)
      sessions.find { |item| item.session_id == opener["session"] }
    end

    # A worktree also holds older cases that were committed to its branch, so the same case can
    # appear more than once. Later entries win: copies in other worktrees, then the checkout,
    # then the case's own worktree.
    def folders
      worktrees = Dir.glob("#{@root}/#{WORKTREES}/*/#{CASES}/*/")
      own, copies = worktrees.partition { |path| worktree_name(path) == File.basename(path) }

      (copies + Dir.glob("#{@root}/#{CASES}/*/") + own).to_h { |path| [File.basename(path), path.chomp("/")] }
    end

    def worktree_name(path)
      path.delete_prefix("#{@root}/#{WORKTREES}/").split("/").first
    end
  end
end
